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
end
