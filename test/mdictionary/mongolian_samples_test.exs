defmodule Mdictionary.MongolianSamplesTest do
  use ExUnit.Case, async: true

  alias Mdictionary.MongolianSamples
  alias Mdictionary.MongolianText

  test "FVS codepoints are categorized" do
    cps = MongolianText.inspect_codepoints(MongolianSamples.with_fvs1())
    assert Enum.any?(cps, &(&1.category == :fvs))
  end

  test "MVS codepoints are categorized" do
    cps = MongolianText.inspect_codepoints(MongolianSamples.with_mvs())
    assert Enum.any?(cps, &(&1.category == :mvs))
  end

  test "search_key preserves FVS in v1 (does not strip)" do
    text = MongolianSamples.with_fvs1()
    key = MongolianText.to_search_key(text)
    assert String.contains?(key, <<0x180B::utf8>>)
  end

  test "search_key strips ZWJ" do
    key = MongolianText.to_search_key(MongolianSamples.mori_with_zwj())
    refute String.contains?(key, <<0x200D::utf8>>)
  end

  test "regression case table is non-empty" do
    assert length(MongolianSamples.regression_cases()) >= 3
  end

  test "normalization v1 vectors match exact expected search_key outputs" do
    for %{name: name, input: input, expected_key: expected} <-
          MongolianSamples.normalization_v1_cases() do
      assert MongolianText.to_search_key(input) == expected,
             "case #{name} produced unexpected search_key"
    end
  end

  test "validate_script distinguishes Traditional Mongolian, Cyrillic, and Latin" do
    assert MongolianText.validate_mongolian_text("ᠮᠣᠷᠢ") == :ok
    assert MongolianText.validate_script("морь", "Cyrl") == :ok
    assert MongolianText.validate_script("mori", "Latn") == :ok

    assert MongolianText.validate_mongolian_text("mori") == {:error, :invalid_script}
    assert MongolianText.validate_script("ᠮᠣᠷᠢ", "Cyrl") == {:error, :invalid_script}
    assert MongolianText.validate_script("ᠮᠣᠷᠢ", "Unknown") == {:error, :unsupported_script}
    assert MongolianText.validate_text("bad\x07bell") == {:error, :invalid_control}
  end
end
