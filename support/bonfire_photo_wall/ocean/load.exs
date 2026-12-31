# Adapter for Ocean's precompiled 1.1.2 Community release only.
# Source builds use Bonfire.PhotoWall.Web.Routes directly.
root = Path.expand("../lib", __DIR__)

for file <- ~w(cover stock photo_wall web/photo_wall_live web/routes) do
  Code.compile_file(Path.join(root, file <> ".ex"))
end

defmodule Bonfire.PhotoWall.OceanRoute do
  def match(host) do
    view = Bonfire.PhotoWall.Web.PhotoWallLive

    {meta, {private, assigns}, pipeline, {Phoenix.LiveView.Plug, Bonfire.Web.Views.DashboardLive}} =
      Bonfire.Web.Router.__match_route__("GET", ["dashboard"], host)

    [:browser, :user_required] = meta.pipe_through
    {_, _, _, session} = meta.phoenix_live_view
    opts = [action: :index, router: Bonfire.Web.Router, as: :photo_wall]

    {%{
       meta
       | route: "/photos",
         log_module: view,
         plug_opts: :index,
         mfa: {view, :__live__, 0},
         phoenix_live_view: {view, :index, opts, session}
     }, {%{private | phoenix_live_view: {view, opts, session}}, assigns}, pipeline,
     {Phoenix.LiveView.Plug, :index}}
  end
end

r = Bonfire.Web.Router

if r.__match_route__("GET", ["photos"], "localhost") == :error do
  Bonfire.PhotoWall.OceanRoute.match("localhost")

  {:ok, {^r, [abstract_code: {:raw_abstract_v1, forms}]}} =
    :beam_lib.chunks(:code.which(r), [:abstract_code])

  {:ok, tokens, _} =
    :erl_scan.string(
      ~c"match(<<\"GET\">>, [<<\"photos\">>], Host) -> 'Elixir.Bonfire.PhotoWall.OceanRoute':match(Host)."
    )

  {:ok, {:function, _, _, 3, [extra]}} = :erl_parse.parse_form(tokens)

  patched =
    Enum.map(forms, fn
      {:function, line, :__match_route__, 3, clauses} ->
        {:function, line, :__match_route__, 3, [extra | clauses]}

      form ->
        form
    end)

  {:ok, ^r, bin, _} = :compile.forms(patched, [:return, :debug_info])
  {:module, ^r} = :code.load_binary(r, :code.which(r), bin)
end

{%{
   pipe_through: [:browser, :user_required],
   phoenix_live_view: {Bonfire.PhotoWall.Web.PhotoWallLive, _, _, _}
 }, _, _, _} =
  r.__match_route__("GET", ["photos"], "localhost")
