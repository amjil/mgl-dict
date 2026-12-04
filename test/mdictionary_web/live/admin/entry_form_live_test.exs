defmodule MdictionaryWeb.Admin.EntryFormLiveTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Live Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "live-a",
        lemma_text: "ᠠ",
        definition_text: "first sense",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{entry: entry, path: ~p"/admin/entries/#{entry.id}"}
  end

  test "renders the sense, pronunciation, example and etymology sections", %{
    conn: conn,
    path: path
  } do
    {:ok, _lv, basic_html} = live(conn, path)
    assert basic_html =~ ~s(id="definition-form")

    {:ok, _lv, forms_html} = live(conn, path <> "?tab=forms")
    assert forms_html =~ ~s(id="pronunciation-form")
    assert forms_html =~ ~s(id="written-form")

    {:ok, _lv, context_html} = live(conn, path <> "?tab=context")
    assert context_html =~ ~s(id="example-form")
    assert context_html =~ ~s(id="etymology-form")
    assert context_html =~ "origin_text"

    {:ok, _lv, relations_html} = live(conn, path <> "?tab=relations")
    assert relations_html =~ ~s(id="relation-form")

    {:ok, _lv, revisions_html} = live(conn, path <> "?tab=revisions")
    assert revisions_html =~ "mn-entry-card"

    # Unknown tab falls back to basic.
    {:ok, _lv, fallback_html} = live(conn, path <> "?tab=bogus")
    assert fallback_html =~ ~s(id="definition-form")
  end

  test "adds, edits and removes senses through the page", %{conn: conn, entry: entry, path: path} do
    {:ok, lv, _html} = live(conn, path)

    lv
    |> form("#definition-form", definition: %{definition_text: "second sense"})
    |> render_submit()

    assert length(Lexicon.get_entry!(entry.id).definitions) == 2

    [first, second] = Enum.sort_by(Lexicon.get_entry!(entry.id).definitions, & &1.sense_number)

    lv
    |> form("#definition-#{second.id}", definition: %{definition_text: "renamed sense"})
    |> render_submit()

    assert Enum.any?(
             Lexicon.get_entry!(entry.id).definitions,
             &(&1.definition_text == "renamed sense")
           )

    html =
      lv
      |> element("button[phx-click=delete_definition][phx-value-id='#{second.id}']")
      |> render_click()

    assert html =~ "ᠤᠰᠠᠳᠬᠠᠭᠳᠠᠯ᠎ᠠ"
    assert length(Lexicon.get_entry!(entry.id).definitions) == 1

    html =
      lv
      |> element("button[phx-click=delete_definition][phx-value-id='#{first.id}']")
      |> render_click()

    assert html =~ "ᠢᠳᠡᠪᠬᠢᠲᠡᠢ ᠨᠢᠭᠡ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠦᠯᠡᠳᠡᠬᠦ ᠶᠣᠰᠣᠲᠠᠢ"
  end

  test "a sense used by an example cannot be removed from the page", %{
    conn: conn,
    entry: entry,
    path: path
  } do
    {:ok, extra} = Lexicon.add_definition(entry.id, %{"definition_text" => "used sense"})
    {:ok, _} = Lexicon.add_example(entry.id, %{sentence_text: "ᠠ", definition_id: extra.id})

    {:ok, lv, _html} = live(conn, path)

    html =
      lv
      |> element("button[phx-click=delete_definition][phx-value-id='#{extra.id}']")
      |> render_click()

    assert html =~ "ᠡᠨᠡ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠵᠢᠰᠢᠶ᠎ᠡ ᠳᠦ ᠬᠡᠷᠡᠭᠯᠡᠭᠳᠡᠵᠦ ᠪᠤᠢ"
    assert length(Lexicon.get_entry!(entry.id).definitions) == 2
  end

  test "adds a pronunciation and an example linked to a sense", %{
    conn: conn,
    entry: entry,
    path: path
  } do
    {:ok, lv, _html} = live(conn, path <> "?tab=forms")

    lv
    |> form("#pronunciation-form", pronunciation: %{ipa: "ʔɑ"})
    |> render_submit()

    [lemma] = Lexicon.get_entry!(entry.id).lemmas
    assert [%{ipa: "ʔɑ"}] = lemma.pronunciations

    [definition] = Lexicon.get_entry!(entry.id).definitions

    {:ok, lv, _html} = live(conn, path <> "?tab=context")

    lv
    |> form("#example-form",
      example: %{sentence_text: "ᠠ ᠵᠢᠰᠢᠶ᠎ᠡ", definition_id: definition.id}
    )
    |> render_submit()

    [example] = Lexicon.get_entry!(entry.id).examples
    assert example.definition_id == definition.id
  end

  test "adds a structured etymology from the page", %{conn: conn, entry: entry, path: path} do
    {:ok, lv, _html} = live(conn, path <> "?tab=context")

    lv
    |> form("#etymology-form",
      etymology: %{
        etymology_text: "loan word",
        origin_language_code: "sa",
        origin_text: "ᠠᠮᠢᠲᠠ"
      }
    )
    |> render_submit()

    [et] = Lexicon.get_entry!(entry.id).etymologies
    assert et.origin_language_code == "sa"
    assert et.origin_text == "ᠠᠮᠢᠲᠠ"
  end
end
