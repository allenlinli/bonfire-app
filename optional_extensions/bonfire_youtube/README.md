# Bonfire YouTube

Optional Mix application. Add `bonfire_youtube = "./optional_extensions/bonfire_youtube"` to Bonfire config/deps.path alongside [the RSS reader](https://github.com/allenlinli/bonfire_rss/tree/feat/reader-ui). Rebuild and restart. No separate migrations. Run `mix test` here to test the connector without a database.

Set BONFIRE_RSS_PUBLIC_URL to your HTTPS origin and set BONFIRE_RSS_YOUTUBE_CLIENT_ID and BONFIRE_RSS_YOUTUBE_CLIENT_SECRET in the server environment. Register /bonfire_rss/accounts/youtube/callback under the same origin. Do not commit credentials. Remove this dependency and rebuild to disable the connector.
Enable YouTube Data API v3 and grant youtube.readonly. Local web callback http://127.0.0.1:4100/bonfire_rss/accounts/youtube/callback is supported. Optional BONFIRE_RSS_YOUTUBE_API_KEY enables public statistics. Automatic import runs once per authorization. Previously imported RSS subscriptions remain when the connector is removed.
