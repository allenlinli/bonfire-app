# On the running release, use bin/bonfire rpc 'Code.eval_file("/tmp/verify_native_zh_tw.exs")'.
# Read only the shipped PO files. Exercise the compiled backend, not the browser dictionary.
defmodule NativeTwCheck do
  @domains ~w(bonfire_editor_milkdown bonfire_encrypt bonfire_forums bonfire_geolocate bonfire_rss bonfire_translation bonfire_ui_console needle)
  @backend Bonfire.Common.Localise.Gettext

  def run do
    base = Application.app_dir(:bonfire, "priv/localisation/zh_TW/LC_MESSAGES")
    paths = Path.wildcard(Path.join(base, "*.po"))

    counts =
      Map.new(paths, fn path ->
        domain = Path.basename(path, ".po")
        messages = Expo.PO.parse_file!(path).messages
        for msg <- messages, do: verify!(domain, msg)
        {domain, length(messages)}
      end)

    for domain <- @domains do
      count = Map.fetch!(counts, domain)
      true = count > 0
      module = Module.concat(@backend, "T_zh_TW_" <> domain)
      true = Code.ensure_loaded?(module)
      true = File.regular?(:code.which(module))
      app = String.to_existing_atom(domain)
      {:ok, version} = :application.get_key(app, :vsn)
      IO.puts("#{domain} v#{version} • #{count} OK")
    end

    IO.puts("PASS #{map_size(counts)} domains / #{Enum.sum(Map.values(counts))} messages")
  end

  defp verify!(domain, msg) do
    key = IO.iodata_to_binary(msg.msgid)
    ctx = if msg.msgctxt, do: IO.iodata_to_binary(msg.msgctxt)
    plural = Map.get(msg, :msgid_plural)
    value = IO.iodata_to_binary(if plural, do: Map.fetch!(msg.msgstr, 0), else: msg.msgstr)

    bindings =
      Regex.scan(~r/%\{(\w+)\}/u, value) |> Map.new(fn [s, k] -> {String.to_atom(k), s} end)

    result =
      if plural do
        @backend.lngettext(
          "zh_TW",
          domain,
          ctx,
          key,
          IO.iodata_to_binary(plural),
          3,
          Map.put(bindings, :count, 3)
        )
      else
        @backend.lgettext("zh_TW", domain, ctx, key, bindings)
      end

    expected = if plural, do: String.replace(value, "%{count}", "3"), else: value

    unless expected != "" and result == {:ok, expected},
      do: raise("Mismatch in #{domain}: #{key}")
  end
end

NativeTwCheck.run()
