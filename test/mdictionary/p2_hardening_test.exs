defmodule Mdictionary.P2HardeningTest do
  use MdictionaryWeb.ConnCase, async: true

  import Mdictionary.DataCase, only: [errors_on: 1]

  alias Mdictionary.Imports
  alias Mdictionary.Lexicon
  alias Mdictionary.Search
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "P2 Hardening Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "p2-hard-1",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠠᠮᠢᠲᠠᠨ ᠮᠣᠷᠢ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    {:ok, _} = Indexer.index_entry(published.id)

    %{source: source, entry: published, lemma: Lexicon.primary_lemma(published)}
  end

  describe "strict 36-char UUID validation" do
    test "rejects arbitrary 16-byte binaries across domain contexts" do
      sixteen_bytes = "0123456789abcdef"
      assert byte_size(sixteen_bytes) == 16

      assert Lexicon.get_entry(sixteen_bytes) == nil
      assert Lexicon.get_published_entry(sixteen_bytes) == nil
      assert Sources.get_source(sixteen_bytes) == nil
      assert Imports.get_batch(sixteen_bytes) == nil
      assert Indexer.index_entry(sixteen_bytes) == {:error, :not_found}
    end
  end

  describe "URL scheme whitelist" do
    test "rejects non-http(s) URLs on pronunciations and sources", %{lemma: lemma} do
      for bad_url <- [
            "javascript:alert(1)",
            "data:text/html,hi",
            "//evil.example/a.mp3",
            "http://"
          ] do
        assert {:error, pron_cs} = Lexicon.add_pronunciation(lemma.id, %{audio_url: bad_url})
        assert errors_on(pron_cs)[:audio_url]

        assert {:error, src_cs} =
                 Sources.create_source(%{
                   name: "Bad URL Source",
                   source_type: "dictionary",
                   license_code: "CC-BY-4.0",
                   license_url: bad_url
                 })

        assert errors_on(src_cs)[:license_url]
      end

      assert {:ok, _} =
               Lexicon.add_pronunciation(lemma.id, %{
                 audio_url: "https://cdn.example.com/mori.mp3"
               })

      assert {:ok, _} =
               Sources.create_source(%{
                 name: "Valid URL Source",
                 source_type: "dictionary",
                 license_code: "CC-BY-4.0",
                 license_url: "https://creativecommons.org/licenses/by/4.0/"
               })
    end
  end

  describe "short definition query guard" do
    test "skips definition substring match for queries shorter than 3 chars, matches >= 3", %{
      entry: entry
    } do
      # 2-char substring inside definition ("ᠠᠮ") should not trigger definition full scan
      {:ok, %{data: short_hits}} = Search.search("ᠠᠮ")
      refute Enum.any?(short_hits, &(&1.id == entry.id and &1.match_type == "definition"))

      # 3+ char substring ("ᠠᠮᠢᠲᠠᠨ") matches definition normally
      {:ok, %{data: def_hits}} = Search.search("ᠠᠮᠢᠲᠠᠨ")
      assert Enum.any?(def_hits, &(&1.id == entry.id and &1.match_type == "definition"))
    end
  end

  describe "Admin API pagination & status validation" do
    test "GET /api/v1/admin/entries supports q, status, pagination and rejects invalid status", %{
      conn: conn,
      source: source
    } do
      {:ok, _draft} =
        Lexicon.create_entry(%{
          entry_code: "p2-draft-1",
          lemma_text: "ᠨᠣᠮ",
          definition_text: "book",
          part_of_speech: "noun",
          source_id: source.id
        })

      resp =
        get(conn, ~p"/api/v1/admin/entries", q: "ᠮᠣᠷᠢ", status: "published", page: 1, per_page: 1)

      assert %{
               "data" => [%{"entry_code" => "p2-hard-1"}],
               "meta" => %{"page" => 1, "per_page" => 1, "total" => 1, "has_more" => false}
             } = json_response(resp, 200)

      bad = get(build_conn(), ~p"/api/v1/admin/entries", status: "bogus")
      assert %{"error" => %{"code" => "invalid_status_filter"}} = json_response(bad, 400)
    end

    test "GET /api/v1/admin/reviews returns pagination meta and rejects invalid status", %{
      conn: conn
    } do
      resp = get(conn, ~p"/api/v1/admin/reviews", status: "approved", page: 1, per_page: 10)

      assert %{
               "data" => [%{"entry_code" => "p2-hard-1", "status" => "approved"}],
               "meta" => %{"page" => 1, "per_page" => 10, "total" => 1, "has_more" => false}
             } = json_response(resp, 200)

      bad = get(build_conn(), ~p"/api/v1/admin/reviews", status: "bogus")
      assert %{"error" => %{"code" => "invalid_status_filter"}} = json_response(bad, 400)
    end
  end
end
