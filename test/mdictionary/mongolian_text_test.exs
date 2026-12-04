defmodule Mdictionary.MongolianTextTest do
  use ExUnit.Case, async: true

  alias Mdictionary.MongolianText

  test "normalization_version is set" do
    assert MongolianText.normalization_version() == "1"
  end

  test "normalize_unicode applies NFC" do
    # composed vs decomposed a + combining acute (Latin control sample)
    nfd = :unicode.characters_to_nfd_binary("é")
    assert MongolianText.normalize_unicode(nfd) == "é"
  end

  test "to_search_key strips ZWJ/ZWNJ but keeps Mongolian letters" do
    text = "ᠮᠣᠷᠢ" <> <<0x200D::utf8>> <> "ᠨ"
    key = MongolianText.to_search_key(text)
    refute String.contains?(key, <<0x200D::utf8>>)
    assert String.contains?(key, "ᠮᠣᠷᠢ")
  end

  test "validate_text rejects empty and overly long input" do
    assert MongolianText.validate_text("") == {:error, :empty}
    assert MongolianText.validate_text("   ") == {:error, :empty}
    assert MongolianText.validate_text(String.duplicate("ᠠ", 501)) == {:error, :too_long}
    assert MongolianText.validate_text("ᠨᠣᠮ") == :ok
  end

  test "inspect_codepoints labels FVS and MVS" do
    fvs = <<0x180B::utf8>>
    mvs = <<0x180E::utf8>>

    assert [%{category: :fvs}] = MongolianText.inspect_codepoints(fvs)
    assert [%{category: :mvs}] = MongolianText.inspect_codepoints(mvs)
  end
end
