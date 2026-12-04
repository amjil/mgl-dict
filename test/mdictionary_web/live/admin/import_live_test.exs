defmodule MdictionaryWeb.Admin.ImportLiveTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Imports
  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias Mdictionary.Workers.{CommitImport, ProcessImport}

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Live Import Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  test "uploads a CSV file via allow_upload and queues ProcessImport", %{
    conn: conn,
    source: source
  } do
    {:ok, lv, _html} = live(conn, ~p"/admin/imports")

    csv = "entry_code,lemma_text,definition_text,part_of_speech\nlv-1,ᠮᠣᠷᠢ,horse,noun\n"

    upload =
      file_input(lv, "#import-upload-form", :import_file, [
        %{name: "words.csv", content: csv, type: "text/csv"}
      ])

    assert render_upload(upload, "words.csv") =~ "words.csv"

    {:error, {:live_redirect, %{to: to}}} =
      lv
      |> form("#import-upload-form", upload: %{source_id: source.id, format: "csv"})
      |> render_submit()

    assert to =~ "/admin/imports/"
    batch_id = to |> String.split("/") |> List.last()

    assert_enqueued(worker: ProcessImport, args: %{"batch_id" => batch_id})
  end

  test "import show live receives PubSub progress updates and queues CommitImport", %{
    conn: conn,
    source: source
  } do
    content =
      Jason.encode!([
        %{
          entry_code: "lv-show-1",
          lemma_text: "ᠨᠠᠷᠠ",
          definition_text: "sun",
          part_of_speech: "noun"
        }
      ])

    {:ok, batch} = Imports.create_batch_from_content(content, "json", source.id, name: "lv-show")

    {:ok, lv, html} = live(conn, ~p"/admin/imports/#{batch.id}")
    assert html =~ "ᠬᠦᠯᠢᠶᠡᠵᠦ ᠪᠤᠢ"

    # Run ProcessImport; PubSub updates LiveView automatically
    assert :ok = perform_job(ProcessImport, %{"batch_id" => batch.id})
    html = render(lv)
    assert html =~ "ᠪᠡᠯᠡᠨ"
    assert html =~ "ᠨᠠᠷᠠ"

    # Click Commit drafts -> queues CommitImport and updates status to importing
    html = lv |> element("button[phx-click=commit]") |> render_click()
    assert html =~ "ᠣᠷᠤᠭᠤᠯᠵᠤ ᠪᠤᠢ"
    assert_enqueued(worker: CommitImport, args: %{"batch_id" => batch.id})

    # Run CommitImport; PubSub updates LiveView to completed
    assert :ok =
             perform_job(CommitImport, %{"batch_id" => batch.id, "submit_for_review" => false})

    html = render(lv)
    assert html =~ "ᠳᠠᠭᠤᠰᠤᠭᠰᠠᠨ"
    assert html =~ "ᠦᠭᠡ ᠨᠡᠭᠡᠭᠡᠬᠦ"
  end
end
