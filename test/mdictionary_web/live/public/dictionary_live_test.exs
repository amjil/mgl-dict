defmodule MdictionaryWeb.Public.DictionaryLiveTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mdictionary.Lexicon
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})
    pl_tag = Lexicon.ensure_grammatical_tag!("pl", %{label_en: "plural", label_mn: "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Public Dict Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0",
        license_url: "https://creativecommons.org/licenses/by/4.0/"
      })

    {:ok, mori} =
      Lexicon.create_entry(%{
        entry_code: "pub-mori",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    mori_lemma = Lexicon.primary_lemma(mori)

    {:ok, _} =
      Lexicon.add_written_form(mori_lemma.id, %{form_text: "ᠮᠣᠷᠢᠨ", form_type: "variant"})

    {:ok, morph} =
      Lexicon.add_morphological_form(mori_lemma.id, %{
        form_text: "ᠮᠣᠷᠢᠳ",
        grammatical_tag_id: pl_tag.id
      })

    {:ok, _} = Lexicon.approve_morphological_form(morph.id)

    {:ok, _} =
      Lexicon.add_pronunciation(mori_lemma.id, %{
        notation: "ᠮᠣᠷᠢ",
        ipa: "mɔrʲ",
        audio_url: "https://cdn.example.com/mori.mp3"
      })

    {:ok, _} = Lexicon.add_example(mori.id, %{sentence_text: "ᠮᠣᠷᠢ ᠬᠤᠷᠳᠤᠨ ᠭᠦᠶᠦᠨ᠎ᠡ"})

    {:ok, _} =
      Lexicon.add_etymology(mori.id, %{
        etymology_text: "ᠡᠷᠲᠡᠨ ᠦ ᠮᠣᠩᠭᠣᠯ ᠦᠭᠡ",
        origin_language_code: "xgn",
        origin_text: "morin"
      })

    {:ok, mori} = Lexicon.submit_for_review(mori)
    {:ok, mori} = Lexicon.approve_entry(mori)
    {:ok, _} = Indexer.index_entry(mori.id)

    # Create a second published entry linked via an approved synonym relation
    {:ok, adugu} =
      Lexicon.create_entry(%{
        entry_code: "pub-adugu",
        lemma_text: "ᠠᠳᠤᠭᠤ",
        definition_text: "ᠮᠣᠷᠢᠨ ᠰᠦᠷᠦᠭ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, adugu} = Lexicon.submit_for_review(adugu)
    {:ok, adugu} = Lexicon.approve_entry(adugu)
    {:ok, _} = Indexer.index_entry(adugu.id)

    {:ok, rel} =
      Lexicon.add_relation(mori.id, %{target_entry_id: adugu.id, relation_type: "synonym"})

    {:ok, _} = Lexicon.approve_relation(rel.id)

    # Create a draft entry that must never leak to public views
    {:ok, draft} =
      Lexicon.create_entry(%{
        entry_code: "pub-secret-draft",
        lemma_text: "ᠨᠢᠭᠤᠴᠠ",
        definition_text: "draft only",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{mori: mori, adugu: adugu, draft: draft}
  end

  test "home page showcases published entries and hides drafts", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/")
    assert html =~ "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ"
    assert html =~ "ᠮᠣᠷᠢ"
    assert html =~ "ᠠᠳᠤᠭᠤ"
    refute html =~ "ᠨᠢᠭᠤᠴᠠ"
    refute html =~ ~s(href="/admin")
  end

  test "live search finds exact lemmas and shows morphology banner for inflected forms", %{
    conn: conn,
    mori: mori
  } do
    {:ok, lv, _html} = live(conn, ~p"/")

    html =
      lv
      |> form("#pub-search-form", search: %{q: "ᠮᠣᠷᠢᠳ"})
      |> render_submit()

    assert html =~ "ᠬᠡᠯᠪᠡᠷᠢ ᠶᠢᠨ ᠵᠠᠳᠠᠯᠭ᠎ᠠ"
    assert html =~ "ᠮᠣᠷᠢ"
    assert html =~ "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"
    assert html =~ ~p"/entries/#{mori.id}"
  end

  test "entry reading canvas renders full approved lexicon details and hides unapproved children",
       %{conn: conn, mori: mori} do
    # Add an unapproved example after publish — must remain hidden on the public page
    {:ok, _unapproved} = Lexicon.add_example(mori.id, %{sentence_text: "ᠪᠠᠲᠤᠯᠠᠭᠳᠠᠭᠠᠳᠦᠢ ᠵᠢᠰᠢᠶ᠎ᠡ"})

    {:ok, _lv, html} = live(conn, ~p"/entries/#{mori.id}")

    assert html =~ "ᠮᠣᠷᠢ"
    assert html =~ "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ"
    assert html =~ "/mɔrʲ/"
    assert html =~ "https://cdn.example.com/mori.mp3"
    assert html =~ "ᠮᠣᠷᠢᠨ"
    assert html =~ "ᠮᠣᠷᠢᠳ"
    assert html =~ "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"
    assert html =~ "ᠮᠣᠷᠢ ᠬᠤᠷᠳᠤᠨ ᠭᠦᠶᠦᠨ᠎ᠡ"
    assert html =~ "ᠡᠷᠲᠡᠨ ᠦ ᠮᠣᠩᠭᠣᠯ ᠦᠭᠡ"
    assert html =~ "ᠠᠳᠤᠭᠤ"
    assert html =~ "Public Dict Source"

    refute html =~ "ᠪᠠᠲᠤᠯᠠᠭᠳᠠᠭᠠᠳᠦᠢ ᠵᠢᠰᠢᠶ᠎ᠡ"
  end

  test "unpublished or malformed entry id renders clean not-found state", %{
    conn: conn,
    draft: draft
  } do
    {:ok, _lv, draft_html} = live(conn, ~p"/entries/#{draft.id}")
    assert draft_html =~ "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
    refute draft_html =~ "ᠨᠢᠭᠤᠴᠠ"

    {:ok, _lv, bad_html} = live(conn, ~p"/entries/not-a-uuid")
    assert bad_html =~ "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  end

  test "random word button opens a published entry and admin link appears only for granted sessions",
       %{conn: conn} do
    admin_conn =
      init_test_session(conn, %{
        "current_user_id" => Ecto.UUID.generate(),
        "current_scopes" => ["dictionary:review"]
      })

    {:ok, lv, html} = live(admin_conn, ~p"/")
    assert html =~ ~s(href="/admin")

    lv
    |> element(".pub-random-btn")
    |> render_click()

    assert render(lv) =~ "pub-entry-sheet"
  end
end
