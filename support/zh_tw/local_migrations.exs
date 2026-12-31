# Path dependencies outside the main checkout ship migrations in their own applications.
for app <- [:bonfire_rss, :bonfire_whatsapp] do
  dir = Application.app_dir(app, "priv/repo/migrations")
  IO.inspect(Ecto.Migrator.run(Bonfire.Common.Repo, dir, :up, all: true), label: Atom.to_string(app))
end

# External social checkout. Apply only the missing import view on older snapshots.
path = Application.app_dir(:bonfire_social, "priv/repo/migrations/20261216000001_import_subscription.exs")
if File.regular?(path) do
  Code.require_file(path)
  Ecto.Migrator.up(Bonfire.Common.Repo, 20261216000001, Bonfire.Social.Repo.Migrations.ImportSubscription)
end
