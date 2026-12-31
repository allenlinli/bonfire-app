defmodule Bonfire.X.ProviderTest do
  use ExUnit.Case
  alias Bonfire.X.Provider

  test "paid API needs explicit opt-in" do
    assert Provider.enabled?() == (System.get_env("BONFIRE_RSS_X_ENABLE_PAID_READS") == "true")
    refute Provider.loopback?()
  end

  test "reads only ten posts via supplied transport" do
    request = fn
      "https://api.x.com/2/users/me", _ ->
        {:ok, %{"data" => %{"id" => "42"}}}

      "https://api.x.com/2/users/42/timelines/reverse_chronological", opts ->
        assert opts[:params][:max_results] == 10
        {:ok, %{"data" => [], "includes" => %{"users" => []}}}
    end

    assert {:ok, [], false} = Provider.load("fixture", request)
  end
end
