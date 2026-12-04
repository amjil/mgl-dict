defmodule MdictionaryWeb.Admin.ReviewWorkbenchTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Workbench Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "wb-a",
        lemma_text: "ᠠ",
        definition_text: "sense a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, _} = Lexicon.submit_for_review(entry)
    %{entry: entry}
  end

  defp session_conn(conn, scopes) do
    init_test_session(conn, %{
      "current_user_id" => Ecto.UUID.generate(),
      "current_scopes" => scopes
    })
  end

  test "reject stores the custom comment and moves the task to the rejected tab", %{
    conn: conn,
    entry: entry
  } do
    {:ok, lv, html} = live(session_conn(conn, ["dictionary:manage"]), ~p"/admin/reviews")
    assert html =~ "wb-a"
    assert html =~ "sense a"

    lv
    |> form("form[phx-change=update_comment]", %{"comment" => "needs work"})
    |> render_change()

    lv
    |> element("button[phx-click=reject][phx-value-id='#{entry.id}']")
    |> render_click()

    %{tasks: [task]} = Lexicon.list_review_tasks_paginated(status: "rejected")
    assert task.entry_id == entry.id
    assert task.review_comment == "needs work"

    {:ok, _lv, rejected_html} =
      live(session_conn(conn, ["dictionary:manage"]), ~p"/admin/reviews?status=rejected")

    assert rejected_html =~ "needs work"
    refute rejected_html =~ "phx-click=\"approve\""
  end

  test "edit link is shown only for dictionary:manage", %{conn: conn, entry: entry} do
    {:ok, _lv, manage_html} = live(session_conn(conn, ["dictionary:manage"]), ~p"/admin/reviews")
    assert manage_html =~ ~s(href="/admin/entries/#{entry.id}")

    {:ok, _lv, review_html} = live(session_conn(conn, ["dictionary:review"]), ~p"/admin/reviews")
    refute review_html =~ ~s(href="/admin/entries/#{entry.id}")
  end

  test "invalid status and page params fall back safely", %{conn: conn} do
    {:ok, _lv, html} =
      live(session_conn(conn, ["dictionary:review"]), "/admin/reviews?status=bogus&page=-3")

    assert html =~ "wb-a"
  end

  test "search_relation_targets excludes the current entry and matches by code or lemma", %{
    entry: entry
  } do
    assert Lexicon.search_relation_targets("wb") == []

    {:ok, _} = Lexicon.approve_entry(Lexicon.get_entry!(entry.id))

    assert [%{entry_code: "wb-a", lemma_text: "ᠠ"}] = Lexicon.search_relation_targets("wb")
    assert [%{entry_code: "wb-a"}] = Lexicon.search_relation_targets("ᠠ")
    assert [] = Lexicon.search_relation_targets("wb", exclude_id: entry.id)
    assert [%{entry_code: "wb-a"}] = Lexicon.search_relation_targets("", exclude_id: "bad")
  end
end
