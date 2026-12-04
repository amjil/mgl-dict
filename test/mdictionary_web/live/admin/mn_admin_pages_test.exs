defmodule MdictionaryWeb.Admin.MnAdminPagesTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Page Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "mn-page-a",
        lemma_text: "ᠠᠳᠤᠭᠤ",
        definition_text: "horse",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, other} =
      Lexicon.create_entry(%{
        entry_code: "mn-page-b",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "other",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{entry: entry, other: other}
  end

  describe "Lexicon.entry_status_counts/0" do
    test "aggregates counts per status in one query", %{entry: _} do
      counts = Lexicon.entry_status_counts()
      assert counts.total >= 2
      assert counts.draft >= 2
      assert counts.published == 0
    end
  end

  describe "Lexicon.list_entries_paginated/1" do
    test "filters by lemma text and entry code", %{entry: entry} do
      %{entries: by_lemma} = Lexicon.list_entries_paginated(q: "ᠠᠳᠤᠭᠤ")
      assert Enum.map(by_lemma, & &1.id) == [entry.id]

      %{entries: by_code} = Lexicon.list_entries_paginated(q: "mn-page-b")
      assert [%{entry_code: "mn-page-b"}] = by_code
    end

    test "treats LIKE wildcards literally and ignores unknown status" do
      %{entries: none, meta: meta} = Lexicon.list_entries_paginated(q: "%")
      assert none == []
      assert meta.total == 0

      %{meta: all} = Lexicon.list_entries_paginated(status: "bogus")
      assert all.total >= 2
    end

    test "paginates with has_more" do
      %{entries: [_], meta: meta} = Lexicon.list_entries_paginated(per_page: 1)
      assert meta.has_more
      assert meta.total_pages >= 2
    end
  end

  describe "DashboardLive" do
    test "renders pure Mongolian dashboard with rail and IME toggle", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/admin")
      assert html =~ "ᠲᠣᠯᠢ ᠵᠠᠰᠠᠭᠤᠷᠢ"
      assert html =~ "mn-ime-mode-toggle"
      assert html =~ "/admin/sources"
    end
  end

  describe "EntryIndexLive" do
    test "search and status filter sync to the URL", %{conn: conn, entry: entry} do
      {:ok, lv, html} = live(conn, ~p"/admin/entries")
      assert html =~ "ᠠᠳᠤᠭᠤ"
      assert html =~ "ᠮᠣᠷᠢ"

      html =
        lv
        |> form("#entry-search-form", filter: %{q: "ᠠᠳᠤᠭᠤ"})
        |> render_change()

      assert html =~ "ᠠᠳᠤᠭᠤ"
      refute html =~ "ᠮᠣᠷᠢ"
      assert_patch(lv, ~p"/admin/entries?#{%{"q" => "ᠠᠳᠤᠭᠤ"}}")
      assert html =~ ~p"/admin/entries/#{entry.id}"
    end

    test "status query param filters list", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/admin/entries?status=published")
      assert html =~ "mn-empty"
    end
  end

  describe "SourceIndexLive" do
    test "creates and edits a source", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/admin/sources")
      assert html =~ "Page Source"

      html =
        lv
        |> form("#source-form",
          source: %{name: "New Source", source_type: "corpus", license_code: "MIT"}
        )
        |> render_submit()

      assert html =~ "New Source"

      source = Enum.find(Sources.list_sources(), &(&1.name == "New Source"))
      assert source.source_type == "corpus"

      html =
        lv |> element("button[phx-click=edit][phx-value-id='#{source.id}']") |> render_click()

      assert html =~ "New Source"
    end

    test "flags sources with unknown license as not publishable", %{conn: conn} do
      {:ok, _} =
        Sources.create_source(%{
          name: "Unknown Src",
          source_type: "dictionary",
          license_code: "unknown"
        })

      {:ok, _lv, html} = live(conn, ~p"/admin/sources")
      assert html =~ "mn-badge--invalid"
    end
  end
end
