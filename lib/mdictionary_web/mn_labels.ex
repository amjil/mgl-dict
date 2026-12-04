defmodule MdictionaryWeb.MnLabels do
  @moduledoc """
  Pure Traditional Mongolian UI label helpers for Admin LiveViews.
  """

  def entry_status("draft"), do: "ᠨᠣᠣᠷᠣᠭ"
  def entry_status("pending_review"), do: "ᠰᠢᠨᠵᠢᠯᠡᠬᠦ"
  def entry_status("published"), do: "ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ"
  def entry_status("rejected"), do: "ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ"
  def entry_status("archived"), do: "ᠬᠠᠳᠠᠭᠠᠯᠠᠭᠰᠠᠨ"
  def entry_status(_), do: "—"

  def review_status("pending"), do: "ᠬᠦᠯᠢᠶᠡᠵᠦ ᠪᠤᠢ"
  def review_status("approved"), do: "ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def review_status("rejected"), do: "ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ"
  def review_status("cancelled"), do: "ᠪᠣᠯᠢᠭᠰᠠᠨ"
  def review_status(_), do: "—"

  def import_status("pending"), do: "ᠬᠦᠯᠢᠶᠡᠵᠦ ᠪᠤᠢ"
  def import_status("validating"), do: "ᠰᠢᠯᠭᠠᠵᠤ ᠪᠤᠢ"
  def import_status("preview_ready"), do: "ᠪᠡᠯᠡᠨ"
  def import_status("importing"), do: "ᠣᠷᠤᠭᠤᠯᠵᠤ ᠪᠤᠢ"
  def import_status("completed"), do: "ᠳᠠᠭᠤᠰᠤᠭᠰᠠᠨ"
  def import_status("failed"), do: "ᠠᠯᠳᠠᠭ᠎ᠠ"
  def import_status("cancelled"), do: "ᠪᠣᠯᠢᠭᠰᠠᠨ"
  def import_status(_), do: "—"

  def record_status("pending"), do: "ᠬᠦᠯᠢᠶᠡᠵᠦ ᠪᠤᠢ"
  def record_status("valid"), do: "ᠵᠥᠪ"
  def record_status("invalid"), do: "ᠪᠤᠷᠤᠭᠤ"
  def record_status("imported"), do: "ᠣᠷᠤᠭᠰᠠᠨ"
  def record_status("skipped"), do: "ᠠᠯᠭᠠᠰᠠᠭᠰᠠᠨ"
  def record_status("error"), do: "ᠠᠯᠳᠠᠭ᠎ᠠ"
  def record_status(_), do: "—"

  def source_type("internal"), do: "ᠳᠣᠲᠤᠭᠠᠳᠤ"
  def source_type("dictionary"), do: "ᠲᠣᠯᠢ ᠪᠢᠴᠢᠭ"
  def source_type("corpus"), do: "ᠬᠥᠮᠥᠷᠭᠡ"
  def source_type("academic"), do: "ᠡᠷᠳᠡᠮ ᠰᠢᠨᠵᠢᠯᠭᠡ"
  def source_type("community"), do: "ᠨᠡᠶᠢᠭᠡᠮᠯᠢᠭ"
  def source_type(other) when is_binary(other) and other != "", do: other
  def source_type(_), do: "—"

  def pos_label(nil), do: "—"
  def pos_label(%{label_mn: mn}) when is_binary(mn) and mn != "", do: mn
  def pos_label(%{code: code}), do: pos_code(code)

  def pos_code("noun"), do: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"
  def pos_code("verb"), do: "ᠦᠢᠯᠡ ᠦᠭᠡ"
  def pos_code("adjective"), do: "ᠲᠡᠮᠳᠡᠭ ᠦᠭᠡ"
  def pos_code("adverb"), do: "ᠳᠠᠶᠢᠪᠤᠷ ᠦᠭᠡ"
  def pos_code("particle"), do: "ᠰᠤᠯᠠ ᠦᠭᠡ"
  def pos_code("interjection"), do: "ᠠᠶᠠᠯᠭᠤ ᠦᠭᠡ"
  def pos_code(code) when is_binary(code), do: code
  def pos_code(_), do: "—"

  def written_form_type("variant"), do: "ᠬᠤᠪᠢᠯᠪᠤᠷᠢ"
  def written_form_type("historical"), do: "ᠲᠡᠦᠬᠡᠨ"
  def written_form_type("orthographic"), do: "ᠵᠥᠪ ᠪᠢᠴᠢᠯᠭᠡ"
  def written_form_type("other"), do: "ᠪᠤᠰᠤᠳ"
  def written_form_type(_), do: "—"

  def relation_type("synonym"), do: "ᠣᠶᠢᠷ᠎ᠠ ᠤᠳᠬ᠎ᠠ"
  def relation_type("antonym"), do: "ᠡᠰᠡᠷᠭᠦ ᠤᠳᠬ᠎ᠠ"
  def relation_type("derived"), do: "ᠡᠭᠦᠰᠦᠭᠰᠡᠨ"
  def relation_type("related"), do: "ᠬᠣᠯᠪᠣᠭᠠᠲᠠᠢ"
  def relation_type("compound"), do: "ᠨᠡᠶᠢᠯᠡᠮᠡᠯ"
  def relation_type("variant"), do: "ᠬᠤᠪᠢᠯᠪᠤᠷᠢ"
  def relation_type(_), do: "—"

  def source_type_options do
    [
      {"ᠳᠣᠲᠤᠭᠠᠳᠤ", "internal"},
      {"ᠲᠣᠯᠢ ᠪᠢᠴᠢᠭ", "dictionary"},
      {"ᠬᠥᠮᠥᠷᠭᠡ", "corpus"},
      {"ᠡᠷᠳᠡᠮ ᠰᠢᠨᠵᠢᠯᠭᠡ", "academic"},
      {"ᠨᠡᠶᠢᠭᠡᠮᠯᠢᠭ", "community"}
    ]
  end

  def entry_status_options do
    [
      {"ᠪᠦᠭᠦᠳᠡ", ""},
      {"ᠨᠣᠣᠷᠣᠭ", "draft"},
      {"ᠰᠢᠨᠵᠢᠯᠡᠬᠦ", "pending_review"},
      {"ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ", "published"},
      {"ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ", "rejected"},
      {"ᠬᠠᠳᠠᠭᠠᠯᠠᠭᠰᠠᠨ", "archived"}
    ]
  end

  def quality_issue(%{code: :missing_lemma}), do: "ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ"
  def quality_issue(%{code: :missing_definition}), do: "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ"
  def quality_issue(%{code: :missing_pos}), do: "ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ ᠰᠣᠩᠭᠣᠭᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  def quality_issue(%{code: :invalid_source_license}), do: "ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯᠲᠡᠢ ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠬᠡᠷᠡᠭᠲᠡᠢ"
  def quality_issue(%{code: :invalid_lemma_text}), do: "ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠶᠢᠨ ᠪᠢᠴᠢᠯᠭᠡ ᠪᠤᠷᠤᠭᠤ"
  def quality_issue(%{code: :example_missing_source}), do: "ᠵᠢᠰᠢᠶ᠎ᠡ ᠳᠦ ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠬᠡᠷᠡᠭᠲᠡᠢ"
  def quality_issue(_), do: "ᠴᠢᠨᠠᠷ ᠤᠨ ᠰᠢᠯᠭᠠᠯᠲᠠ ᠳᠤ ᠲᠡᠩᠴᠡᠭᠰᠡᠨ ᠦᠭᠡᠢ"

  def revision_summary("create"), do: "ᠦᠦᠰᠬᠡᠭᠰᠡᠨ"
  def revision_summary("edit"), do: "ᠵᠠᠰᠠᠭᠰᠠᠨ"
  def revision_summary("edit_published"), do: "ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ ᠦᠭᠡ ᠵᠠᠰᠠᠭᠰᠠᠨ"
  def revision_summary("submit"), do: "ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠭᠰᠡᠨ"
  def revision_summary("approve"), do: "ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def revision_summary("reject"), do: "ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ"
  def revision_summary(other) when is_binary(other), do: other
  def revision_summary(_), do: "—"

  def tag_label(nil), do: "—"
  def tag_label(%{label_mn: mn}) when is_binary(mn) and mn != "", do: mn
  def tag_label(%{code: code}), do: tag_code(code)

  def tag_code("pl"), do: "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"
  def tag_code("sg"), do: "ᠭᠠᠩᠴᠠ ᠲᠣᠭ᠎ᠠ"
  def tag_code("gen"), do: "ᠬᠠᠷᠢᠶᠠᠯᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("dat"), do: "ᠥᠭᠬᠦ ᠣᠷᠣᠰᠢᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("acc"), do: "ᠵᠢᠭᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("abl"), do: "ᠭᠠᠷᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("ins"), do: "ᠦᠢᠯᠡᠳᠬᠦ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("com"), do: "ᠬᠠᠮᠲᠤᠷᠠᠬᠤ ᠶᠢᠨ ᠲᠡᠶᠢᠨ ᠶᠠᠯᠭᠠᠯ"
  def tag_code("refl"), do: "ᠡᠵᠡᠨ ᠳᠦ ᠬᠠᠮᠠᠭᠠᠲᠤ"
  def tag_code("past"), do: "ᠥᠩᠭᠡᠷᠡᠭᠰᠡᠨ ᠴᠠᠭ"
  def tag_code("pres"), do: "ᠣᠳᠣ ᠴᠠᠭ"
  def tag_code("fut"), do: "ᠢᠷᠡᠭᠡᠳᠦᠢ ᠴᠠᠭ"
  def tag_code("imp"), do: "ᠵᠠᠬᠢᠷᠠᠬᠤ ᠲᠥᠯᠥᠪ"
  def tag_code(code) when is_binary(code), do: code
  def tag_code(_), do: "—"

  def language_label("mn"), do: "ᠮᠣᠩᠭᠣᠯ"
  def language_label("zh"), do: "ᠬᠢᠲᠠᠳ"
  def language_label("en"), do: "ᠠᠩᠭᠯᠢ"
  def language_label("sa"), do: "ᠰᠠᠩᠰᠺᠷᠢᠲ"
  def language_label("bo"), do: "ᠲᠥᠪᠡᠳ"
  def language_label("xgn"), do: "ᠡᠷᠲᠡᠨ ᠦ ᠮᠣᠩᠭᠣᠯ"
  def language_label(other) when is_binary(other) and other != "", do: other
  def language_label(_), do: "—"

  def script_label("Mong"), do: "ᠮᠣᠩᠭᠣᠯ ᠪᠢᠴᠢᠭ"
  def script_label("Cyrl"), do: "ᠺᠢᠷᠢᠯ"
  def script_label("Latn"), do: "ᠯᠠᠲᠢᠨ"
  def script_label(other) when is_binary(other) and other != "", do: other
  def script_label(_), do: "—"

  @doc "Translates stored English batch-level import error strings into Traditional Mongolian."
  def import_batch_error("Import file is empty"), do: "ᠹᠠᠶᠢᠯ ᠬᠣᠭᠣᠰᠣᠨ ᠪᠠᠶᠢᠨ᠎ᠠ"
  def import_batch_error("Import file is missing"), do: "ᠹᠠᠶᠢᠯ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  def import_batch_error("Unable to read import file"), do: "ᠹᠠᠶᠢᠯ ᠤᠩᠰᠢᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  def import_batch_error("Malformed CSV syntax"), do: "CSV ᠪᠦᠲᠦᠴᠡ ᠪᠤᠷᠤᠭᠤ"
  def import_batch_error("Malformed JSON payload"), do: "JSON ᠪᠦᠲᠦᠴᠡ ᠪᠤᠷᠤᠭᠤ"
  def import_batch_error("Import parsing failed"), do: "ᠹᠠᠶᠢᠯ ᠵᠠᠳᠠᠯᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"

  def import_batch_error("Validation failed due to internal error"),
    do: "ᠰᠢᠯᠭᠠᠯᠲᠠ ᠠᠮᠵᠢᠯᠲᠠ ᠦᠭᠡᠢ"

  def import_batch_error("Import commit failed due to internal error"),
    do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠠᠮᠵᠢᠯᠲᠠ ᠦᠭᠡᠢ"

  def import_batch_error("Invalid JSON item at row " <> _), do: "JSON ᠮᠥᠷ ᠦᠨ ᠪᠦᠲᠦᠴᠡ ᠪᠤᠷᠤᠭᠤ"
  def import_batch_error("Invalid JSONL object at line " <> _), do: "JSONL ᠮᠥᠷ ᠦᠨ ᠪᠦᠲᠦᠴᠡ ᠪᠤᠷᠤᠭᠤ"
  def import_batch_error(msg) when is_binary(msg), do: msg
  def import_batch_error(_), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠠᠮᠵᠢᠯᠲᠠ ᠦᠭᠡᠢ"

  @doc "Translates semicolon-delimited stored English import record errors into Traditional Mongolian."
  def import_record_error(msg) when is_binary(msg) do
    msg
    |> String.split("; ", trim: true)
    |> Enum.map_join("᠂ ", &translate_record_issue/1)
  end

  def import_record_error(_), do: "—"

  defp translate_record_issue("Missing lemma_text"), do: "ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠳᠤᠲᠠᠭᠤ"
  defp translate_record_issue("Missing definition_text"), do: "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠳᠤᠲᠠᠭᠤ"
  defp translate_record_issue("Missing part_of_speech"), do: "ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ ᠳᠤᠲᠠᠭᠤ"

  defp translate_record_issue("Unknown part_of_speech: " <> code),
    do: "ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ ᠲᠠᠨᠢᠭᠳᠠᠬᠤ ᠦᠭᠡᠢ (#{code})"

  defp translate_record_issue("entry_code already exists: " <> code),
    do: "ᠺᠣᠳ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ (#{code})"

  defp translate_record_issue("Duplicate entry_code in batch: " <> code),
    do: "ᠪᠦᠯᠦᠭ ᠳᠣᠲᠣᠷ᠎ᠠ ᠺᠣᠳ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ (#{code})"

  defp translate_record_issue("Lemma already exists: " <> lemma),
    do: "ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ (#{lemma})"

  defp translate_record_issue("Duplicate lemma in batch: " <> lemma),
    do: "ᠪᠦᠯᠦᠭ ᠳᠣᠲᠣᠷ᠎ᠠ ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ (#{lemma})"

  defp translate_record_issue("Import batch missing source"), do: "ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠳᠤᠲᠠᠭᠤ"
  defp translate_record_issue("Source not found"), do: "ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"

  defp translate_record_issue("Source license is not clear/publishable"),
    do: "ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯᠲᠡᠢ ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠬᠡᠷᠡᠭᠲᠡᠢ"

  defp translate_record_issue("failed to create entry"), do: "ᠦᠭᠡ ᠦᠦᠰᠬᠡᠵᠦ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  defp translate_record_issue("entry_code " <> _), do: "ᠺᠣᠳ ᠪᠤᠷᠤᠭᠤ ᠪᠤᠶᠤ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ"
  defp translate_record_issue(other), do: other

  def source_field_error(:name), do: "ᠨᠡᠷ᠎ᠡ ᠣᠷᠤᠭᠤᠯᠤᠨ᠎ᠠ ᠤᠤ"
  def source_field_error(:license_code), do: "ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯ ᠦᠨ ᠺᠣᠳ ᠣᠷᠤᠭᠤᠯᠤᠨ᠎ᠠ ᠤᠤ"
  def source_field_error(:license_url), do: "http/https ᠬᠣᠯᠪᠣᠭᠠᠰᠤ ᠣᠷᠤᠭᠤᠯᠤᠨ᠎ᠠ ᠤᠤ"
  def source_field_error(:publication_year), do: "ᠵᠥᠪ ᠣᠨ ᠣᠷᠤᠭᠤᠯᠤᠨ᠎ᠠ ᠤᠤ"
  def source_field_error(_), do: "ᠪᠤᠷᠤᠭᠤ ᠤᠳᠬ᠎ᠠ"

  def written_form_type_options do
    [
      {"ᠬᠤᠪᠢᠯᠪᠤᠷᠢ", "variant"},
      {"ᠲᠡᠦᠬᠡᠨ", "historical"},
      {"ᠵᠥᠪ ᠪᠢᠴᠢᠯᠭᠡ", "orthographic"},
      {"ᠪᠤᠰᠤᠳ", "other"}
    ]
  end

  def relation_type_options do
    [
      {"ᠣᠶᠢᠷ᠎ᠠ ᠤᠳᠬ᠎ᠠ", "synonym"},
      {"ᠡᠰᠡᠷᠭᠦ ᠤᠳᠬ᠎ᠠ", "antonym"},
      {"ᠡᠭᠦᠰᠦᠭᠰᠡᠨ", "derived"},
      {"ᠬᠣᠯᠪᠣᠭᠠᠲᠠᠢ", "related"},
      {"ᠨᠡᠶᠢᠯᠡᠮᠡᠯ", "compound"},
      {"ᠬᠤᠪᠢᠯᠪᠤᠷᠢ", "variant"}
    ]
  end

  def review_status_options do
    [
      {"ᠬᠦᠯᠢᠶᠡᠵᠦ ᠪᠤᠢ", "pending"},
      {"ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "approved"},
      {"ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ", "rejected"}
    ]
  end

  def import_format_options do
    [
      {"JSONL", "jsonl"},
      {"JSON", "json"},
      {"CSV", "csv"}
    ]
  end

  def record_status_options do
    [
      {"ᠪᠦᠭᠦᠳᠡ", ""},
      {"ᠵᠥᠪ", "valid"},
      {"ᠪᠤᠷᠤᠭᠤ", "invalid"},
      {"ᠣᠷᠤᠭᠰᠠᠨ", "imported"},
      {"ᠠᠯᠳᠠᠭ᠎ᠠ", "error"}
    ]
  end

  def audit_action("entry.approved"), do: "ᠦᠭᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("entry.rejected"), do: "ᠦᠭᠡ ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ"
  def audit_action("written_form.approved"), do: "ᠪᠢᠴᠢᠯᠭᠡ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("morphological_form.approved"), do: "ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("pronunciation.approved"), do: "ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("example.approved"), do: "ᠵᠢᠰᠢᠶ᠎ᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("etymology.approved"), do: "ᠢᠵᠠᠭᠤᠷ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("lexical_relation.approved"), do: "ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
  def audit_action("import.batch_created"), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠦᠦᠰᠬᠡᠭᠰᠡᠨ"
  def audit_action("import.batch_validated"), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠰᠢᠯᠭᠠᠭᠰᠠᠨ"
  def audit_action("import.batch_committed"), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠭᠦᠢᠴᠡᠳᠬᠡᠭᠰᠡᠨ"
  def audit_action("import.files_cleaned"), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠶᠢᠨ ᠹᠠᠶᠢᠯ ᠴᠡᠪᠡᠷᠯᠡᠭᠰᠡᠨ"
  def audit_action("search.index_rebuilt"), do: "ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ ᠰᠢᠨᠡᠴᠢᠯᠡᠭᠰᠡᠨ"
  def audit_action(other) when is_binary(other), do: other
  def audit_action(_), do: "—"

  def audit_action_options do
    [
      {"ᠪᠦᠭᠦᠳᠡ", ""},
      {"ᠦᠭᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "entry.approved"},
      {"ᠦᠭᠡ ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ", "entry.rejected"},
      {"ᠪᠢᠴᠢᠯᠭᠡ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "written_form.approved"},
      {"ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "morphological_form.approved"},
      {"ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "pronunciation.approved"},
      {"ᠵᠢᠰᠢᠶ᠎ᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "example.approved"},
      {"ᠢᠵᠠᠭᠤᠷ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "etymology.approved"},
      {"ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ", "lexical_relation.approved"},
      {"ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠦᠦᠰᠬᠡᠭᠰᠡᠨ", "import.batch_created"},
      {"ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠰᠢᠯᠭᠠᠭᠰᠠᠨ", "import.batch_validated"},
      {"ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠭᠦᠢᠴᠡᠳᠬᠡᠭᠰᠡᠨ", "import.batch_committed"},
      {"ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ ᠰᠢᠨᠡᠴᠢᠯᠡᠭᠰᠡᠨ", "search.index_rebuilt"}
    ]
  end

  def resource_type("lexicon_entry"), do: "ᠦᠭᠡ"
  def resource_type("written_form"), do: "ᠪᠢᠴᠢᠯᠭᠡ ᠬᠡᠯᠪᠡᠷᠢ"
  def resource_type("morphological_form"), do: "ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ"
  def resource_type("pronunciation"), do: "ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ"
  def resource_type("example"), do: "ᠵᠢᠰᠢᠶ᠎ᠡ"
  def resource_type("etymology"), do: "ᠢᠵᠠᠭᠤᠷ"
  def resource_type("lexical_relation"), do: "ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ"
  def resource_type("import_batch"), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ"
  def resource_type("search_index"), do: "ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ"
  def resource_type(other) when is_binary(other), do: other
  def resource_type(_), do: "—"

  def upload_error(:too_large), do: "ᠹᠠᠶᠢᠯ 5MB ᠡᠴᠡ ᠬᠡᠲᠦᠷᠡᠭᠰᠡᠨ"
  def upload_error(:not_accepted), do: "ᠵᠥᠪᠬᠡᠨ CSV᠂ JSON᠂ JSONL ᠹᠠᠶᠢᠯ ᠳᠡᠮᠵᠢᠨ᠎ᠡ"
  def upload_error(:too_many_files), do: "ᠨᠢᠭᠡ ᠤᠳᠠᠭ᠎ᠠ ᠵᠥᠪᠬᠡᠨ ᠨᠢᠭᠡ ᠹᠠᠶᠢᠯ ᠠᠴᠢᠶᠠᠯᠠᠨ᠎ᠠ"
  def upload_error(_), do: "ᠹᠠᠶᠢᠯ ᠠᠴᠢᠶᠠᠯᠠᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"

  def import_error(:missing_source), do: "ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠰᠣᠩᠭᠣᠨ᠎ᠠ ᠤᠤ"
  def import_error(:missing_or_invalid_source), do: "ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯᠲᠡᠢ ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠬᠡᠷᠡᠭᠲᠡᠢ"
  def import_error(:unsupported_format), do: "ᠳᠡᠮᠵᠢᠬᠦ ᠦᠭᠡᠢ ᠬᠡᠯᠪᠡᠷᠢ"
  def import_error(:empty_file), do: "ᠹᠠᠶᠢᠯ ᠬᠣᠭᠣᠰᠣᠨ ᠪᠠᠶᠢᠨ᠎ᠠ"
  def import_error(:file_too_large), do: "ᠹᠠᠶᠢᠯ 5MB ᠡᠴᠡ ᠬᠡᠲᠦᠷᠡᠭᠰᠡᠨ"
  def import_error(:invalid_status), do: "ᠣᠳᠣ ᠶᠢᠨ ᠲᠥᠯᠥᠪ ᠲᠦ ᠭᠦᠢᠴᠡᠳᠬᠡᠬᠦ ᠪᠣᠯᠤᠮᠵᠢ ᠦᠭᠡᠢ"
  def import_error(:not_found), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  def import_error(_), do: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠠᠮᠵᠢᠯᠲᠠ ᠦᠭᠡᠢ"

  def search_mode_options do
    [
      {"ᠪᠦᠭᠦᠳᠡ", "auto"},
      {"ᠶᠠᠭ", "exact"},
      {"ᠡᠬᠢᠯᠡᠯ", "prefix"}
    ]
  end

  def match_type("exact"), do: "ᠶᠠᠭ ᠲᠣᠬᠢᠷᠠᠭᠰᠠᠨ"
  def match_type("nfc"), do: "ᠶᠠᠭ ᠲᠣᠬᠢᠷᠠᠭᠰᠠᠨ"
  def match_type("search_key"), do: "ᠶᠠᠭ ᠲᠣᠬᠢᠷᠠᠭᠰᠠᠨ"
  def match_type("variant"), do: "ᠪᠢᠴᠢᠯᠭᠡ ᠬᠤᠪᠢᠯᠪᠤᠷᠢ"
  def match_type("morphology"), do: "ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ"
  def match_type("prefix"), do: "ᠡᠬᠢᠯᠡᠯ"
  def match_type("definition"), do: "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ"
  def match_type(_), do: "—"
end
