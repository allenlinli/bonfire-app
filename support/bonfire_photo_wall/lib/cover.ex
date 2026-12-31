defmodule Bonfire.PhotoWall.Cover do
  @moduledoc "Local art direction and the complete vocabulary allowed to reach Pexels."
  defp themes,
    do: [
      {"ocean", ~r/海洋|海邊|海灘|衝浪|大海|\b(sea|beach|surf|ocean)\b/iu, 198},
      {"mountains", ~r/登山|爬山|山景|健行|\b(mountains?|hiking|alps)\b/iu, 158},
      {"forest", ~r/森林|樹木|自然|\b(forest|trees|nature)\b/iu, 137},
      {"city", ~r/都市|城市|街拍|建築|\b(city|street|architecture)\b/iu, 225},
      {"travel", ~r/旅行|旅遊|出遊|\b(travel|trip|vacation)\b/iu, 28},
      {"coffee", ~r/咖啡|\b(coffee|cafe|espresso)\b/iu, 25},
      {"food", ~r/美食|料理|烘焙|\b(food|dinner|cooking)\b/iu, 14},
      {"cats", ~r/貓|猫|\b(cats?|kitten)\b/iu, 36},
      {"dogs", ~r/狗|犬|\b(dogs?|puppy)\b/iu, 42},
      {"music", ~r/音樂|演唱會|\b(music|concert|jazz)\b/iu, 287},
      {"technology", ~r/科技|程式|軟體|\b(tech|technology|coding|elixir|ai)\b/iu, 236},
      {"flowers", ~r/花朵|賞花|櫻花|\b(flowers?|garden)\b/iu, 340},
      {"sunset", ~r/夕陽|日落|晚霞|\bsunset\b/iu, 358}
    ]

  def topics, do: Enum.map(themes(), &elem(&1, 0))

  def build(text, id) do
    tags =
      Regex.scan(~r/[#＃]([\p{L}\p{N}_-]{1,48})/u, text, capture: :all_but_first) |> List.flatten()

    seed = :erlang.phash2({id, text})

    {topic, _, hue} =
      Enum.find_value(tags ++ [text], fn part ->
        Enum.find(themes(), fn {_, pattern, _} -> Regex.match?(pattern, part) end)
      end) || {nil, nil, rem(seed, 360)}

    %{topic: topic, seed: seed, tag: List.first(tags), hue: hue, sun: 18 + rem(seed, 64)}
  end
end
