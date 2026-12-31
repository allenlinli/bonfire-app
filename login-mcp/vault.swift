import Foundation
import LocalAuthentication
import Security
import Darwin

// Only the native helper handles the service token. It has no "print token" command.
let service = "local.bonfire.login-mcp.service-account.v1"
let vault = "Bonfire Agent"
let opPath = ["/etc/profiles/per-user/\(NSUserName())/bin/op", "/opt/homebrew/bin/op", "/usr/local/bin/op"].first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/usr/local/bin/op"
let key: [String:Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: service, kSecAttrAccount as String: vault
]

enum Failure: Int32, Error {
    case input = 2, denied, missing, keychain, invalidAccount, wrongVault, unavailableItem, cli
}

struct Record: Codable {
    let token: String
    let vaultID: String
}
struct Identity: Decodable { let type: String }
struct Vault: Decodable { let id: String; let name: String }

func onlyVault(_ identity: Identity, _ visible: [Vault], pinned: String?) throws -> String {
    guard identity.type == "SERVICE_ACCOUNT" else { throw Failure.invalidAccount }
    guard visible.count == 1, visible[0].name == vault, !visible[0].id.isEmpty,
          pinned == nil || visible[0].id == pinned else { throw Failure.wrongVault }
    return visible[0].id
}

func present() throws -> Bool {
    var query = key
    query[kSecReturnAttributes as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return false }
    guard status == errSecSuccess else { throw Failure.keychain }
    return true
}

func stored() throws -> Record {
    var query = key
    query[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    guard status == errSecSuccess, let bytes = result as? Data,
          let record = try? JSONDecoder().decode(Record.self, from: bytes),
          !record.vaultID.isEmpty else { throw Failure.keychain }
    return record
}

func save(_ record: Record) throws {
    let data = try JSONEncoder().encode(record)
    var entry = key
    entry[kSecAttrLabel as String] = "Bonfire Login MCP — " + vault
    entry[kSecValueData as String] = data
    var status = SecItemAdd(entry as CFDictionary, nil)
    if status == errSecDuplicateItem {
        status = SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    }
    guard status == errSecSuccess else { throw Failure.keychain }
}

func confirm(_ reason: String) throws {
    let auth = LAContext()
    auth.touchIDAuthenticationAllowableReuseDuration = 0
    auth.localizedCancelTitle = "拒絕"
    let policy = LAPolicy.deviceOwnerAuthentication
    guard auth.canEvaluatePolicy(policy, error: nil) else { throw Failure.denied }
    let done = DispatchSemaphore(value: 0)
    let approved = DispatchSemaphore(value: 0)
    auth.evaluatePolicy(policy, localizedReason: reason) { ok, _ in
        if ok { approved.signal() }
        done.signal()
    }
    guard done.wait(timeout:.now() + 60) == .success,
          approved.wait(timeout:.now()) == .success else {
        auth.invalidate()
        throw Failure.denied
    }
}

func serviceEnvironment(_ token: String) throws -> [String:String] {
    guard token.hasPrefix("ops_"), token.count > 12,
          !token.contains(where: { $0.isWhitespace || $0.isNewline }) else { throw Failure.invalidAccount }
    return ["HOME":NSHomeDirectory(), "PATH":"/usr/bin:/bin:/usr/sbin:/sbin", "LANG":"en_US.UTF-8",
            "OP_BIOMETRIC_UNLOCK_ENABLED":"false", "OP_SERVICE_ACCOUNT_TOKEN":token]
}

struct ScopedCLI {
    let token: String
    func request(_ args: [String], failure: Failure) throws -> Data {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: opPath)
        proc.arguments = args + ["--format=json", "--no-color", "--cache=false"]
        proc.environment = try serviceEnvironment(token)
        proc.standardInput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        let output = Pipe()
        proc.standardOutput = output
        try proc.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { throw failure }
        return data
    }

    func validate(_ pinned: String?) throws -> String {
        let decoder = JSONDecoder()
        let identity = try decoder.decode(Identity.self, from: request(["user","get","--me"], failure:.invalidAccount))
        guard identity.type == "SERVICE_ACCOUNT" else { throw Failure.invalidAccount }
        let visible = try decoder.decode([Vault].self, from: request(["vault","list"], failure:.wrongVault))
        return try onlyVault(identity, visible, pinned:pinned)
    }
}

func install(_ token: String, expected: String? = nil) throws {
    let id = try ScopedCLI(token:token).validate(expected)
    try save(Record(token:token, vaultID:id))
    print("Service account verified. One visible vault. Saved in macOS Keychain.")
}

func setup() throws {
    guard isatty(STDIN_FILENO) == 1 else { throw Failure.input }
    try confirm("設定 Bonfire Login MCP 的服務帳戶，只接受單一保管庫「\(vault)」。")
    var buffer = [CChar](repeating:0, count:16384)
    defer { buffer.withUnsafeMutableBytes { _ = memset_s($0.baseAddress!, $0.count, 0, $0.count) } }
    guard readpassphrase("1Password Service Account token (hidden): ", &buffer, buffer.count, RPP_REQUIRE_TTY) != nil
          else { throw Failure.input }
    try install(String(cString:buffer))
}

// Only this separate, explicitly invoked setup command uses a desktop account.
// It cannot be called through the MCP tool set.
func desktop(_ args:[String], raw: Bool = false) throws -> Data {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath:opPath)
    proc.arguments = args + ["--no-color","--cache=false"] + (raw ? ["--raw"] : ["--format=json"])
    proc.environment = ["HOME":NSHomeDirectory(), "USER":NSUserName(), "PATH":"/usr/bin:/bin:/usr/sbin:/sbin",
                        "LANG":"en_US.UTF-8", "OP_BIOMETRIC_UNLOCK_ENABLED":"true"]
    proc.standardInput = FileHandle.nullDevice
    proc.standardError = FileHandle.nullDevice
    let output = Pipe()
    proc.standardOutput = output
    try proc.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    guard proc.terminationStatus == 0 else { throw Failure.cli }
    return data
}

func note(_ message:String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func provision() throws {
    guard try !present() else { throw Failure.keychain }
    let decoder = JSONDecoder()
    struct Account: Decodable { let account_uuid:String }
    let accounts = try decoder.decode([Account].self, from:desktop(["account","list"]))
    guard accounts.count == 1, !accounts[0].account_uuid.isEmpty else { throw Failure.invalidAccount }
    let account = ["--account",accounts[0].account_uuid]
    try confirm("在 1Password 新建「Bonfire Agent」保管庫和 30 天唯讀服務帳戶，將 token 儲存在此 Mac 的鑰匙圈。")
    note("Checking for an existing vault.")
    let all = try decoder.decode([Vault].self, from:desktop(["vault","list"] + account))
    guard !all.contains(where: { $0.name.caseInsensitiveCompare(vault) == .orderedSame }) else { throw Failure.wrongVault }
    note("Creating dedicated empty vault.")
    let created = try decoder.decode(Vault.self, from:desktop(["vault","create",vault] + account))
    guard created.name == vault && !created.id.isEmpty else { throw Failure.wrongVault }
    note("Vault created. Requesting read_items only, expiry 30d.")
    let data = try desktop(["service-account","create",vault,"--expires-in","30d",
                            "--vault",created.id + ":read_items"] + account, raw:true)
    guard let token = String(data:data, encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines),
          !token.isEmpty else { throw Failure.invalidAccount }
    note("Service account created. Saving to Keychain.")
    try save(Record(token:token, vaultID:created.id))
    note("Keychain saved. Verifying service identity and vault scope.")
    let entry = try stored()
    guard entry.vaultID == created.id, entry.token == token else { throw Failure.keychain }
    _ = try ScopedCLI(token:entry.token).validate(created.id)
    note("Verified: Service Account, one visible vault, matching newly created vault ID.")
}

func run(_ args:[String]) throws {
    if args == ["provision"] { try provision(); return }
    if args == ["setup"] { try setup(); return }
    guard try present() else { throw Failure.missing }
    if args == ["status"] { print("configured"); return }
    let verify = args == ["verify"]
    if verify {
        try confirm("核對 Bonfire Login MCP 服務帳戶和「\(vault)」範圍，不讀取登入項目。")
    } else {
        guard args.count == 4, args[0] == "login", let minutes = Int(args[3]), (1...60).contains(minutes),
              args[1].range(of: #"^http://localhost:[0-9]{1,5}$"#, options:.regularExpression) != nil,
              args[2].range(of: #"^[A-Za-z0-9 -]{1,64}$"#, options:.regularExpression) != nil,
              isatty(STDOUT_FILENO) == 0 else { throw Failure.input }
        try confirm("允許 Login MCP 使用「\(vault)」的「\(args[2])」登入 \(args[1])，供 agent 操作網站和截圖 \(minutes) 分鐘。")
    }
    let approvedAt = Int64(Date().timeIntervalSince1970 * 1000)
    let record = try stored()
    let cli = ScopedCLI(token:record.token)
    let id = try cli.validate(record.vaultID)
    if verify { print("Verified service account and single pinned vault."); return }
    let item = try cli.request(["item","get",args[2],"--vault",id,"--reveal"], failure:.unavailableItem)
    guard let obj = try JSONSerialization.jsonObject(with:item) as? [String:Any],
          let actual = obj["vault"] as? [String:Any], actual["id"] as? String == id,
          obj["title"] as? String == args[2], obj["category"] as? String == "LOGIN",
          let fields = obj["fields"] as? [[String:Any]], let urls = obj["urls"] as? [[String:Any]]
          else { throw Failure.unavailableItem }
    let selected = fields.filter { ["USERNAME","PASSWORD"].contains($0["purpose"] as? String ?? "") }
        .map { ["purpose":$0["purpose"] as? String ?? "", "value":$0["value"] as? String ?? ""] }
    let reply:[String:Any] = ["approvedAt":approvedAt, "title":args[2], "category":"LOGIN",
                               "urls":urls.map { ["href":$0["href"] as? String ?? ""] }, "fields":selected]
    FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:reply))
}

#if TEST_SCOPE
let sample = Vault(id:"a",name:vault)
let account = Identity(type:"SERVICE_ACCOUNT")
func valid(_ type:Identity, _ list:[Vault], _ id:String?) -> Bool {
    (try? onlyVault(type,list,pinned:id)) == "a"
}
precondition(valid(account,[sample],nil))
precondition(valid(account,[sample],"a"))
precondition(!valid(account,[sample],"b"))
precondition(!valid(account,[sample,sample],"a"))
precondition(!valid(account,[],nil))
precondition(!valid(account,[Vault(id:"a",name:"Personal")],nil))
precondition(!valid(Identity(type:"MEMBER"),[sample],nil))
precondition((try? serviceEnvironment("")) == nil)
let isolated = try serviceEnvironment("ops_test_fake_input")
precondition(isolated["OP_BIOMETRIC_UNLOCK_ENABLED"] == "false")
precondition(isolated["OP_CONNECT_TOKEN"] == nil && isolated["OP_CONNECT_HOST"] == nil)
print("PASS: service account, unique vault, ID pinning, isolated op environment")
#else
do { try run(Array(CommandLine.arguments.dropFirst())) }
catch {
    let failure = error as? Failure ?? .cli
    FileHandle.standardError.write(Data("Bonfire Login MCP: \(failure)\n".utf8))
    exit(failure.rawValue)
}
#endif
