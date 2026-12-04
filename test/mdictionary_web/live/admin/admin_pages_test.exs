defmodule MdictionaryWeb.Admin.AdminPagesTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias Mdictionary.Workers.RebuildSearchIndex

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Admin Pages Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, e1} =
      Lexicon.create_entry(%{
        entry_code: "adm-mori",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, e2} =
      Lexicon.create_entry(%{
        entry_code: "adm-nom",
        lemma_text: "ᠨᠣᠮ",
        definition_text: "ᠨᠣᠮ ᠪᠢᠴᠢᠭ",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{source: source, e1: e1, e2: e2}
  end

  test "EntryIndexLive filters by Mongolian lemma query and status", %{conn: conn, e1: e1} do
    {:ok, e1} = Lexicon.submit_for_review(e1)
    {:ok, _pub} = Lexicon.approve_entry(e1)

    {:ok, lv, html} = live(conn, ~p"/admin/entries")
    assert html =~ "adm-mori"
    assert html =~ "adm-nom"

    lv
    |> form("#entry-search-form", filter: %{q: "ᠮᠣᠷᠢ", status: "published"})
    |> render_submit()

    filtered = render(lv)
    assert filtered =~ "adm-mori"
    refute filtered =~ "adm-nom"
  end

  test "SourceIndexLive creates and edits a licensed source", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/admin/sources")

    lv
    |> form("#source-form",
      source: %{
        name: "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 1999",
        source_type: "dictionary",
        license_code: "CC-BY-SA-4.0"
      }
    )
    |> render_submit()

    html = render(lv)
    assert html =~ "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 1999"
    assert html =~ "CC-BY-SA-4.0"

    source = Enum.find(Sources.list_sources(), &(&1.name == "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 1999"))

    lv
    |> element("button[phx-click=edit][phx-value-id='#{source.id}']")
    |> render_click()

    lv
    |> form("#source-form", source: %{name: "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 2000"})
    |> render_submit()

    assert render(lv) =~ "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 2000"
    assert Sources.get_source(source.id).name == "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ 2000"
  end

  test "ReviewLive records custom reviewer comment on reject", %{conn: conn, e2: e2} do
    {:ok, _pending} = Lexicon.submit_for_review(e2)
    {:ok, lv, html} = live(conn, ~p"/admin/reviews")
    assert html =~ "ᠨᠣᠮ"

    lv
    |> element("form[phx-change=update_comment]")
    |> render_change(%{"entry_id" => e2.id, "comment" => "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠨᠡᠮᠡᠬᠦ"})

    lv
    |> element("button[phx-click=reject][phx-value-id='#{e2.id}']")
    |> render_click()

    [rejected_task] = Lexicon.list_review_tasks(status: "rejected")
    assert rejected_task.entry_id == e2.id
    assert rejected_task.review_comment == "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠨᠡᠮᠡᠬᠦ"
  end

  test "QualityLive displays clickable duplicate entries and enqueues RebuildSearchIndex", %{
    conn: conn,
    source: source
  } do
    {:ok, dup} =
      Lexicon.create_entry(%{
        entry_code: "adm-mori-dup",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "duplicate entry",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, lv, html} = live(conn, ~p"/admin/quality")
    assert html =~ "adm-mori"
    assert html =~ "adm-mori-dup"
    assert html =~ ~p"/admin/entries/#{dup.id}"

    lv
    |> element("button[phx-click=rebuild_index]")
    |> render_click()

    assert_enqueued(worker: RebuildSearchIndex)
    assert :ok = perform_job(RebuildSearchIndex, %{})
  end
end
