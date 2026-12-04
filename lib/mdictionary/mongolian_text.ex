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

  # Narrow No-Break Space (used before Mongolian case suffixes)
  @nnbsp 0x202F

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
  General text safety validation (non-empty, bounded length, no control chars except whitespace).

  Returns `:ok` or `{:error, reason}`.
  """
  def validate_text(text) when is_binary(text) do
    trimmed = String.trim(text)
    length = String.length(trimmed)

    cond do
      length == 0 -> {:error, :empty}
      length > 500 -> {:error, :too_long}
      contains_disallowed_control?(trimmed) -> {:error, :invalid_control}
      true -> :ok
    end
  end

  def validate_text(_), do: {:error, :invalid_type}

  @doc "Validates text safety and confirms presence of Traditional Mongolian script characters."
  def validate_mongolian_text(text), do: validate_script(text, "Mong")

  @doc """
  Validates text safety and confirms the text matches the expected script code.

  Supported scripts: `"Mong"` (Traditional Mongolian), `"Cyrl"` (Cyrillic), `"Latn"` (Latin).
  """
  def validate_script(text, "Mong") do
    with :ok <- validate_text(text) do
      if has_codepoint_in?(text, 0x1800..0x18AF), do: :ok, else: {:error, :invalid_script}
    end
  end

  def validate_script(text, "Cyrl") do
    with :ok <- validate_text(text) do
      if has_codepoint_in?(text, 0x0400..0x04FF), do: :ok, else: {:error, :invalid_script}
    end
  end

  def validate_script(text, "Latn") do
    with :ok <- validate_text(text) do
      if has_latin_letter?(text), do: :ok, else: {:error, :invalid_script}
    end
  end

  def validate_script(_text, _script), do: {:error, :unsupported_script}

  @doc "Ecto changeset helper enforcing `validate_text/1` on lexicon text fields."
  def validate_text_field(changeset, field) when is_atom(field) do
    Ecto.Changeset.validate_change(changeset, field, fn ^field, value ->
      case validate_text(value) do
        :ok -> []
        {:error, :empty} -> [{field, "can't be blank"}]
        {:error, :too_long} -> [{field, "should be at most 500 character(s)"}]
        {:error, :invalid_control} -> [{field, "contains invalid control characters"}]
        {:error, _} -> [{field, "is invalid"}]
      end
    end)
  end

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

  defp contains_disallowed_control?(text) do
    text
    |> String.to_charlist()
    |> Enum.any?(fn cp ->
      (cp < 0x20 and cp not in [?\t, ?\n, ?\r]) or cp == 0x7F
    end)
  end

  defp has_codepoint_in?(text, range) do
    text |> String.to_charlist() |> Enum.any?(&(&1 in range))
  end

  defp has_latin_letter?(text) do
    text
    |> String.to_charlist()
    |> Enum.any?(fn cp -> (cp >= ?A and cp <= ?Z) or (cp >= ?a and cp <= ?z) end)
  end

  defp codepoint_category(cp) when cp in [@fvs1, @fvs2, @fvs3, @fvs4], do: :fvs
  defp codepoint_category(@mvs), do: :mvs
  defp codepoint_category(@nnbsp), do: :nnbsp
  defp codepoint_category(@zwj), do: :zwj
  defp codepoint_category(@zwnj), do: :zwnj
  defp codepoint_category(cp) when cp in 0x1800..0x18AF, do: :mongolian
  defp codepoint_category(_), do: :other
end
