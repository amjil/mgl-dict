defmodule Mdictionary.P1HardeningTest do
  use MdictionaryWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Mdictionary.DataCase, only: [errors_on: 1]

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "P1 Hardening Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "p1-hard-1",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "horse",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{source: source, entry: entry, lemma: Lexicon.primary_lemma(entry)}
  end

  describe "child record review_status and FK hardening" do
    test "add_* functions force review_status to pending even when approved is passed", %{
      entry: entry,
      lemma: lemma
    } do
      {:ok, other} =
        Lexicon.create_entry(%{
          entry_code: "p1-hard-2",
          lemma_text: "ᠨᠣᠮ",
          definition_text: "book",
          part_of_speech: "noun"
        })

      {:ok, morph} =
        Lexicon.add_morphological_form(lemma.id, %{
          form_text: "ᠮᠣᠷᠢᠳ",
          review_status: "approved"
        })

      {:ok, ex} =
        Lexicon.add_example(entry.id, %{sentence_text: "ᠮᠣᠷᠢ ᠭᠦᠶᠦᠨ᠎ᠡ", review_status: "approved"})

      {:ok, pron} =
        Lexicon.add_pronunciation(lemma.id, %{ipa: "mɔrʲ", review_status: "approved"})

      {:ok, et} =
        Lexicon.add_etymology(entry.id, %{etymology_text: "native", review_status: "approved"})

      {:ok, rel} =
        Lexicon.add_relation(entry.id, %{
          target_entry_id: other.id,
          relation_type: "related",
          review_status: "approved"
        })

      assert morph.review_status == "pending"
      assert ex.review_status == "pending"
      assert pron.review_status == "pending"
      assert et.review_status == "pending"
      assert rel.review_status == "pending"
    end

    test "rejects self-referencing lexical relation and invalid foreign keys cleanly", %{
      entry: entry
    } do
      assert {:error, self_cs} =
               Lexicon.add_relation(entry.id, %{
                 target_entry_id: entry.id,
                 relation_type: "synonym"
               })

      assert errors_on(self_cs)[:target_entry_id]

      assert {:error, fk_cs} =
               Lexicon.add_relation(entry.id, %{
                 target_entry_id: Ecto.UUID.generate(),
                 relation_type: "synonym"
               })

      assert errors_on(fk_cs)[:target_entry_id]

      assert {:error, et_cs} =
               Lexicon.add_etymology(entry.id, %{
                 etymology_text: "bad source fk",
                 source_id: Ecto.UUID.generate()
               })

      assert errors_on(et_cs)[:source_id]
    end
  end

  describe "Admin LiveView UX & role guards" do
    test "DashboardLive renders static stat cards for dictionary:review users", %{conn: conn} do
      review_conn =
        init_test_session(conn, %{
          "current_user_id" => Ecto.UUID.generate(),
          "current_scopes" => ["dictionary:review"]
        })

      {:ok, _lv, html} = live(review_conn, ~p"/admin")
      assert html =~ "mn-stat-card--static"
      assert html =~ ~s(href="/admin/reviews")
      refute html =~ ~s(href="/admin/entries")
    end

    test "EntryFormLive resets sub-form input IDs after adding a child item and omits hidden select required",
         %{conn: conn, entry: entry} do
      {:ok, lv, html} = live(conn, ~p"/admin/entries/#{entry.id}")
      assert html =~ ~s(id="new-def-text-1")
      refute html =~ ~s(phx-change="validate")
      refute html =~ ~r/<select[^>]*required/

      lv
      |> form("#definition-form", definition: %{definition_text: "second sense"})
      |> render_submit()

      updated_html = render(lv)
      assert updated_html =~ ~s(id="new-def-text-2")
    end
  end
end
