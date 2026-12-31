# 1Password service account helper for macOS

Build locally with the Swift toolchain from this directory.

```sh
mkdir -p bin
swiftc -module-cache-path bin/swift-cache vault.swift -o bin/approve
swiftc -D TEST_SCOPE -module-cache-path bin/swift-cache vault.swift -o bin/scope-test
./bin/scope-test
```

The scope tests use synthetic identities and do not access Keychain or 1Password.

Run `./bin/approve provision` only to create a new Bonfire Agent vault and a 30-day read-only service account. This changes the signed-in 1Password account. It requires desktop CLI integration and a single configured account. If setup stops partway through, inspect the account for an existing vault or service account before retrying.

For an existing dedicated vault, use `./bin/approve setup` in a private terminal. Give the service account only read_items on Bonfire Agent. The helper checks visible vaults and pins the vault ID. It cannot independently verify that a manually supplied token lacks write permissions.

Use `./bin/approve verify` to check the stored account and its vault scope. Keychain stores the token. The login operation requires system approval and returns login fields to its calling process over a pipe. Keep the caller and destination trusted and use only dedicated test identities. Never commit the executable, tokens or local settings.
