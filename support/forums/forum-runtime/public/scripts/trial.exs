Code.compiler_options(ignore_module_conflict: true)
Code.eval_file("/lab/groups.exs")
defmodule Trial do
  alias InteropTrial, as: Lab
  def publish(uri) do
    {:ok,group}=Lab.group(uri)
    user=Lab.user()
    title="Bonfire ActivityPub interoperability check · "<>URI.parse(uri).host
    body="<p>Testing federation from a temporary Bonfire instance. One self-reply and a Like / Undo are planned. No response needed. Thank you for providing this testing space.</p>"
    case Bonfire.Posts.publish(current_user: user,post_attrs: %{post_content: %{name: title,html_body: body}},publish_in: group.id,boundary: "public") do
      {:ok,p}->IO.inspect({uri,p.id,Bonfire.Common.URIs.canonical_url(p)},label: "RESULT",width: 240)
      {:error,_}->IO.inspect({uri,:failed},label: "RESULT")
    end
  end
end
