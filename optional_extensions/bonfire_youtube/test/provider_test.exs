defmodule Bonfire.YouTube.ProviderTest do
  use ExUnit.Case
  alias Bonfire.YouTube.Provider

  test "only import validated channels from all pages" do
    request = fn _, opts ->
      assert opts[:params][:mine]
      assert opts[:auth] == {:bearer, "fixture"}

      if opts[:params][:pageToken] do
        {:ok,
         %{
           "items" => [
             %{
               "snippet" => %{
                 "title" => "Channel",
                 "resourceId" => %{"channelId" => "UCBR8-60-B28hp2BmDPdntcQ"}
               }
             }
           ]
         }}
      else
        {:ok, %{"items" => [], "nextPageToken" => "next"}}
      end
    end

    assert {:ok, [channel], false} = Provider.load("fixture", request)

    assert [
             %{
               title: "Channel",
               url: "https://www.youtube.com/feeds/videos.xml?channel_id=UCBR8-60-B28hp2BmDPdntcQ"
             }
           ] = Provider.subscriptions([channel, %{channel | id: "bad"}])
  end

  test "scope is read only" do
    assert {_, _, "https://www.googleapis.com/auth/youtube.readonly"} = Provider.oauth()
  end
end
