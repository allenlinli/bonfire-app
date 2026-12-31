# Bonfire X

Optional Mix application. Add `bonfire_x = "./optional_extensions/bonfire_x"` to Bonfire config/deps.path alongside [the RSS reader](https://github.com/allenlinli/bonfire_rss/tree/feat/reader-ui). Rebuild and restart. No separate migrations. Run `mix test` here to test the connector without a database.

Set BONFIRE_RSS_PUBLIC_URL to your HTTPS origin and set BONFIRE_RSS_X_CLIENT_ID and BONFIRE_RSS_X_CLIENT_SECRET in the server environment. Register /bonfire_rss/accounts/x/callback under the same origin. Do not commit credentials. Remove this dependency and rebuild to disable the connector.
X reads are billed and disabled by default. Only set BONFIRE_RSS_X_ENABLE_PAID_READS=true after approval of the use case, terms and budget. The authenticated view displays up to ten posts and does not import private posts.
