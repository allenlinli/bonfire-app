alias Bonfire.Me.{Accounts,Users}
Application.put_env(:activity_pub,:instance,Keyword.put(Application.fetch_env!(:activity_pub,:instance),:federating,true))
name="interopcheck"
email="interop@localhost.example"
account=Accounts.get_by_email(email) || (case Accounts.signup(%{email: %{email_address: email},credential: %{password: Base.url_encode64(:crypto.strong_rand_bytes(36))}},must_confirm?: false) do
 {:ok, acct}->acct
end)
user=case Users.by_username(name) do
 {:ok,u}->u
 _ -> {:ok,u}=Users.create(%{name: "Bonfire Interop Check",username: name,profile: %{name: "Bonfire Interop Check",summary: "Temporary Bonfire interoperability test account for public testing categories only."},character: %{username: name}},account);u
end
IO.inspect({Bonfire.Web.Endpoint.url(),Bonfire.Me.Characters.character_url(user),Bonfire.Federate.ActivityPub.federating?(user)},label: "RESULT", width: 300)
