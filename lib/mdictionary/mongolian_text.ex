defmodule Mdictionary.MongolianText do
  @moduledoc """
  Traditional Mongolian text helpers.

  Keeps original Unicode text separate from normalized forms and search keys.
  Rules are versioned via `normalization_version/0` so search keys can be rebuilt
  without mutating stored original forms.
  """

  @normalization_version "1"

  # Mongolian Free Variation Selectors
  @fvs1 0x180B
  @fvs2 0x180C
  @fvs3 0x180D
  @fvs4 0x180F

  # Mongolian Vowel Separator
  @mvs 0x180E

  # Zero-width joiners
  @zwj 0x200D
  @zwnj 0x200C

  @doc "Current normalization / search-key rule version."
  def normalization_version, do: @normalization_version

  @doc "Apply Unicode NFC normalization. Preserves FVS/MVS/ZWJ/ZWNJ."
  def normalize_unicode(text) when is_binary(text) do
    :unicode.characters_to_nfc_binary(text)
  end

  @doc """
  Build a search key from original text.

  Version 1 strategy:
  1. NFC normalize
  2. strip ZWJ / ZWNJ only (keep FVS and MVS for now — linguistics TBD)
  3. trim surrounding whitespace
  """
  def to_search_key(text) when is_binary(text) do
    text
    |> normalize_unicode()
    |> strip_codepoints([@zwj, @zwnj])
    |> String.trim()
  end

  @doc """
  Validate Traditional Mongolian-ish input for search/storage.

  Returns `:ok` or `{:error, reason}`.
  """
  def validate_text(text) when is_binary(text) do
    trimmed = String.trim(text)
    length = String.length(trimmed)

    cond do
      length == 0 -> {:error, :empty}
      length > 500 -> {:error, :too_long}
      contains_nul?(trimmed) -> {:error, :invalid_control}
      true -> :ok
    end
  end

  def validate_text(_), do: {:error, :invalid_type}

  @doc "Inspect Unicode codepoints for debugging / QA."
  def inspect_codepoints(text) when is_binary(text) do
    text
    |> String.to_charlist()
    |> Enum.map(fn cp ->
      %{
        codepoint: cp,
        hex:
          Integer.to_string(cp, 16)
          |> String.upcase()
          |> then(&"U+#{String.pad_leading(&1, 4, "0")}"),
        category: codepoint_category(cp)
      }
    end)
  end

  defp strip_codepoints(text, codepoints) do
    text
    |> String.to_charlist()
    |> Enum.reject(&(&1 in codepoints))
    |> List.to_string()
  end

  defp contains_nul?(text), do: String.contains?(text, <<0>>)

  defp codepoint_category(cp) when cp in [@fvs1, @fvs2, @fvs3, @fvs4], do: :fvs
  defp codepoint_category(@mvs), do: :mvs
  defp codepoint_category(@zwj), do: :zwj
  defp codepoint_category(@zwnj), do: :zwnj
  defp codepoint_category(cp) when cp in 0x1800..0x18AF, do: :mongolian
  defp codepoint_category(_), do: :other
end
