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

  @doc """
  Explicit normalization v1 test vectors covering FVS1-4, MVS, NNBSP, ZWJ, ZWNJ,
  and combined sequences with exact expected `search_key` outputs.
  """
  def normalization_v1_cases do
    fvs1 = <<0x180B::utf8>>
    fvs2 = <<0x180C::utf8>>
    fvs3 = <<0x180D::utf8>>
    fvs4 = <<0x180F::utf8>>
    mvs = <<0x180E::utf8>>
    nnbsp = <<0x202F::utf8>>
    zwj = <<0x200D::utf8>>
    zwnj = <<0x200C::utf8>>

    [
      %{name: :fvs1_preserved, input: "ᠠ" <> fvs1, expected_key: "ᠠ" <> fvs1},
      %{name: :fvs2_preserved, input: "ᠣ" <> fvs2, expected_key: "ᠣ" <> fvs2},
      %{name: :fvs3_preserved, input: "ᠲ" <> fvs3, expected_key: "ᠲ" <> fvs3},
      %{name: :fvs4_preserved, input: "ᠮ" <> fvs4, expected_key: "ᠮ" <> fvs4},
      %{
        name: :mvs_preserved,
        input: "ᠨᠠᠷ" <> mvs <> "ᠠ",
        expected_key: "ᠨᠠᠷ" <> mvs <> "ᠠ"
      },
      %{
        name: :nnbsp_suffix_preserved,
        input: "ᠦᠭᠡ" <> nnbsp <> "ᠶᠢᠨ",
        expected_key: "ᠦᠭᠡ" <> nnbsp <> "ᠶᠢᠨ"
      },
      %{
        name: :zwj_stripped_keeps_fvs,
        input: "ᠮᠣᠷᠢ" <> fvs1 <> zwj <> "ᠨ",
        expected_key: "ᠮᠣᠷᠢ" <> fvs1 <> "ᠨ"
      },
      %{
        name: :zwnj_stripped_and_trimmed,
        input: "  ᠨᠣᠮ" <> zwnj <> "  ",
        expected_key: "ᠨᠣᠮ"
      }
    ]
  end
end
