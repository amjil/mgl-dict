defmodule Mdictionary.MongolianSamples do
  @moduledoc """
  Hand-checked Traditional Mongolian samples for search/normalization regression.

  These are fixtures for algorithm changes — update carefully with linguistic review.
  """

  # Common lemmas
  def nom, do: "ᠨᠣᠮ"
  def mori, do: "ᠮᠣᠷᠢ"
  def usun, do: "ᠤᠰᠤᠨ"

  # Form with ZWJ (should still search via search_key after strip)
  def mori_with_zwj do
    "ᠮᠣᠷᠢ" <> <<0x200D::utf8>>
  end

  # FVS sample: letter + FVS1 (kept in search_key for v1)
  def with_fvs1(base \\ "ᠠ") do
    base <> <<0x180B::utf8>>
  end

  # MVS sample
  def with_mvs(base \\ "ᠠ") do
    base <> <<0x180E::utf8>> <> "ᠠ"
  end

  # Negative sample — should not match mori
  def negative_unrelated, do: "ᠲᠡᠮᠦᠷ"

  def regression_cases do
    [
      %{name: :exact_nom, query: nom(), expect_match: true, entry_code: "seed-nom"},
      %{name: :exact_mori, query: mori(), expect_match: true, entry_code: "reg-mori"},
      %{name: :zwj_stripped, query: mori_with_zwj(), expect_match: true, entry_code: "reg-mori"},
      %{
        name: :negative,
        query: negative_unrelated(),
        expect_match: false,
        entry_code: "reg-mori"
      }
    ]
  end
end
