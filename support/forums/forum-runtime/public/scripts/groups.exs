defmodule InteropTrial do
  alias Bonfire.Classify.Categories
  @groups ["https://sh.itjust.works/c/test","https://tarte.nuage-libre.fr/c/testpiefed","https://community.nodebb.org/category/4"]
  def user do
    {:ok,u}=Bonfire.Me.Users.by_username("interopcheck")
    u
  end
  def group(uri) when uri in @groups do
    u=user()
    with {:ok,%{type: :group}=g}<-Bonfire.Federate.ActivityPub.AdapterUtils.get_by_url_ap_id_or_username(uri,user_id: u.id),
         {:ok,group,:full}<-Categories.get_visible(g.id,u),do: {:ok,group}
  end
  def subscribe do
    for uri<-@groups do
      result=with {:ok,g}<-group(uri),
         {:ok,_}<-Categories.follow_group(user(),g),do: {:ok,g.id}
      IO.inspect({uri,result},label: "RESULT",width: 200,limit: 5)
    end
  end
end
