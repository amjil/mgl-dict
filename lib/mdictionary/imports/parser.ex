defmodule Mdictionary.Imports.Parser do
  @moduledoc """
  Parses CSV / JSON / JSONL import payloads into normalized row maps.

  Expected fields (extra keys preserved in payload):
  - entry_code (optional; generated if missing)
  - lemma_text (required)
  - definition_text (required)
  - part_of_speech (required)
  - language_code (default mn)
  - script_code (default Mong)
  """

  alias NimbleCSV.RFC4180, as: CSV

  @doc "Parse file contents for a given format. Returns `{:ok, [map]}` or `{:error, reason}`."
  def parse(content, format) when is_binary(content) and format in ["csv", "json", "jsonl"] do
    content = strip_bom(content)

    case format do
      "csv" -> parse_csv(content)
      "json" -> parse_json(content)
      "jsonl" -> parse_jsonl(content)
    end
  end

  def parse(_, format), do: {:error, {:unsupported_format, format}}

  defp parse_csv(content) do
    if String.trim(content) == "" do
      {:error, :empty_file}
    else
      rows = CSV.parse_string(content, skip_headers: false)

      case rows do
        [] ->
          {:error, :empty_file}

        [header | data_rows] ->
          headers = Enum.map(header, &normalize_header/1)

          parsed =
            data_rows
            |> Enum.reject(&blank_csv_row?/1)
            |> Enum.with_index(1)
            |> Enum.map(fn {values, idx} ->
              trimmed = Enum.map(values, &String.trim/1)

              headers
              |> Enum.zip(trimmed)
              |> Map.new()
              |> normalize_row()
              |> Map.put("_row_number", idx)
            end)

          {:ok, parsed}
      end
    end
  rescue
    e in NimbleCSV.ParseError ->
      {:error, {:csv_parse, Exception.message(e)}}
  end

  defp blank_csv_row?(row) do
    Enum.all?(row, &(String.trim(&1) == ""))
  end

  defp parse_json(content) do
    case Jason.decode(content) do
      {:ok, list} when is_list(list) ->
        list
        |> Enum.with_index(1)
        |> Enum.reduce_while({:ok, []}, fn
          {row, idx}, {:ok, acc} when is_map(row) ->
            normalized =
              row
              |> stringify_map()
              |> normalize_row()
              |> Map.put("_row_number", idx)

            {:cont, {:ok, [normalized | acc]}}

          {_other, idx}, _acc ->
            {:halt, {:error, {:json_row, idx, "expected object"}}}
        end)
        |> case do
          {:ok, rows} -> {:ok, Enum.reverse(rows)}
          error -> error
        end

      {:ok, map} when is_map(map) ->
        {:ok, [map |> stringify_map() |> normalize_row() |> Map.put("_row_number", 1)]}

      {:ok, _other} ->
        {:error, {:json_decode, "expected JSON object or array of objects"}}

      {:error, error} ->
        {:error, {:json_decode, Exception.message(error)}}
    end
  end

  defp parse_jsonl(content) do
    lines =
      content
      |> String.replace("\r\n", "\n")
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    lines
    |> Enum.with_index(1)
    |> Enum.reduce_while({:ok, []}, fn {line, idx}, {:ok, acc} ->
      case Jason.decode(line) do
        {:ok, map} when is_map(map) ->
          row =
            map
            |> stringify_map()
            |> normalize_row()
            |> Map.put("_row_number", idx)

          {:cont, {:ok, [row | acc]}}

        {:ok, _} ->
          {:halt, {:error, {:jsonl_row, idx, "expected object"}}}

        {:error, error} ->
          {:halt, {:error, {:jsonl_row, idx, Exception.message(error)}}}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      other -> other
    end
  end

  defp normalize_row(row) do
    row
    |> Map.update("language_code", "mn", fn
      nil -> "mn"
      "" -> "mn"
      v -> v
    end)
    |> Map.update("script_code", "Mong", fn
      nil -> "Mong"
      "" -> "Mong"
      v -> v
    end)
  end

  defp stringify_map(map) do
    Map.new(map, fn
      {k, v} when is_atom(k) -> {Atom.to_string(k), v}
      {k, v} -> {to_string(k), v}
    end)
  end

  defp normalize_header(h) do
    h
    |> String.trim()
    |> String.downcase()
    |> String.replace(" ", "_")
  end

  defp strip_bom(<<"\uFEFF", rest::binary>>), do: rest
  defp strip_bom(content), do: content
end
