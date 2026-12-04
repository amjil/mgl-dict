defmodule MdictionaryWeb.Admin.P3AdminConsistencyTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Imports
  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "P3 Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  describe "mn_select re-mount ids" do
    test "entry status filter id follows the selected status", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/admin/entries")
      assert html =~ ~s(id="entry-status-filter-")

      html = lv |> form("#entry-search-form", filter: %{status: "draft"}) |> render_change()
      assert html =~ ~s(id="entry-status-filter-draft")
    end

    test "source type select id changes after a successful save", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/admin/sources")
      assert html =~ ~s(id="source-type-select-new-1")

      html =
        lv
        |> form("#source-form",
          source: %{name: "Corpus A", source_type: "corpus", license_code: "CC-BY-4.0"}
        )
        |> render_submit()

      assert html =~ ~s(id="source-type-select-new-2")
    end
  end

  describe "upload keeps file when source is missing" do
    test "does not consume the upload", %{conn: conn} do
      {:ok, lv, _} = live(conn, ~p"/admin/imports")

      upload =
        file_input(lv, "#import-upload-form", :import_file, [
          %{name: "words.jsonl", content: ~s({"entry_code":"x"}\n), type: "application/json"}
        ])

      assert render_upload(upload, "words.jsonl") =~ "words.jsonl"

      html =
        lv
        |> form("#import-upload-form", upload: %{source_id: "", format: "jsonl"})
        |> render_submit()

      # File entry is still listed (not consumed).
      assert html =~ "words.jsonl"
      assert Imports.list_batches() == []
    end
  end

  describe "Admin API consistency" do
    test "import show rejects invalid status and non-strict page", %{conn: conn, source: source} do
      {:ok, batch} =
        Imports.create_batch_from_content(
          Jason.encode!([%{entry_code: "p3-1", lemma_text: "ᠮᠣᠷᠢ", definition_text: "horse"}]),
          "json",
          source.id
        )

      bad = get(conn, ~p"/api/v1/admin/imports/#{batch.id}", status: "bogus")
      assert %{"error" => %{"code" => "invalid_status_filter"}} = json_response(bad, 400)

      ok = get(build_conn(), ~p"/api/v1/admin/imports/#{batch.id}", page: "2abc", per_page: "x")
      assert %{"meta" => %{"page" => 1}} = json_response(ok, 200)

      missing = get(build_conn(), ~p"/api/v1/admin/imports/#{Ecto.UUID.generate()}")
      assert json_response(missing, 404)
    end

    test "entry serialization uses the lowest sense_number definition", %{
      conn: conn,
      source: source
    } do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "p3-sense",
          lemma_text: "ᠨᠣᠮ",
          definition_text: "first sense",
          part_of_speech: "noun",
          source_id: source.id
        })

      {:ok, _} = Lexicon.add_definition(entry.id, %{definition_text: "second sense"})

      resp = get(conn, ~p"/api/v1/admin/entries/#{entry.id}")
      assert %{"data" => %{"definition" => "first sense"}} = json_response(resp, 200)
    end
  end
end
