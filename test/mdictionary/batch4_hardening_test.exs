defmodule Mdictionary.Batch4HardeningTest do
  use MdictionaryWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Mdictionary.Accounts.AdminIdentities
  alias Mdictionary.Audit
  alias Mdictionary.Lexicon
  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Cache, Discovery}
  alias Mdictionary.MongolianText
  alias Mdictionary.Search
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Batch4 Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    %{source: source}
  end

  describe "AdminIdentities OIDC mapping and QualityLive actor labels" do
    test "upserts stable internal UUID for non-UUID sub and renders username in QualityLive", %{
      conn: conn
    } do
      {:ok, first} =
        AdminIdentities.upsert_from_oidc(%{
          issuer: "https://id.example.com/",
          subject: "ext-subject-001",
          username: "bataa",
          display_name: "Bataa"
        })

      {:ok, second} =
        AdminIdentities.upsert_from_oidc(%{
          issuer: "https://id.example.com",
          subject: "ext-subject-001",
          username: "bataa_admin",
          display_name: "Bataa"
        })

      assert first.id == second.id
      assert second.username == "bataa_admin"
      assert AdminIdentities.actor_labels([first.id]) == %{first.id => "bataa_admin"}

      {:ok, _} = Audit.log("entry.approved", actor_id: first.id, resource_type: "lexicon_entry")

      {:ok, _lv, html} = live(conn, ~p"/admin/quality")
      assert html =~ "@bataa_admin"
    end
  end

  describe "OIDC Discovery HTTPS enforcement" do
    setup do
      prev = Application.get_env(:mdictionary, MglId)
      Cache.delete({:discovery, MglId.issuer()})

      on_exit(fn ->
        Cache.delete({:discovery, MglId.issuer()})
        Application.put_env(:mdictionary, MglId, prev)
      end)

      :ok
    end

    test "rejects http issuer and http endpoints when require_https is true" do
      base = Application.get_env(:mdictionary, MglId, [])
      Application.put_env(:mdictionary, MglId, Keyword.put(base, :require_https, true))

      # Configured test issuer is http://mgl-id.test -> rejected before any outbound request
      assert {:error, {:https_required, "issuer", "http://mgl-id.test"}} =
               Discovery.fetch(force: true)

      # HTTPS issuer with a downgraded http token endpoint is rejected
      Application.put_env(
        :mdictionary,
        MglId,
        base
        |> Keyword.put(:require_https, true)
        |> Keyword.put(:issuer, "https://id.secure.test")
      )

      Req.Test.stub(Mdictionary.MglId, fn conn ->
        Req.Test.json(conn, %{
          "issuer" => "https://id.secure.test",
          "authorization_endpoint" => "https://id.secure.test/oauth/authorize",
          "token_endpoint" => "http://id.secure.test/oauth/token",
          "jwks_uri" => "https://id.secure.test/.well-known/jwks.json"
        })
      end)

      assert {:error, {:https_required, "token_endpoint", "http://id.secure.test/oauth/token"}} =
               Discovery.fetch(force: true)
    end
  end

  describe "Query-bound search cursor and morphology keyset cursor pagination" do
    test "rejects reusing a search cursor across a different query or match mode", %{
      conn: conn,
      source: source
    } do
      for {code, lemma} <- [{"b4-1", "ᠮᠣᠷᠢ"}, {"b4-2", "ᠮᠣᠷᠢᠨ"}] do
        {:ok, e} =
          Lexicon.create_entry(%{
            entry_code: code,
            lemma_text: lemma,
            definition_text: "horse",
            part_of_speech: "noun",
            source_id: source.id
          })

        {:ok, e} = Lexicon.submit_for_review(e)
        {:ok, e} = Lexicon.approve_entry(e)
        {:ok, _} = Indexer.index_entry(e.id)
      end

      {:ok, %{meta: %{next_cursor: cursor}}} = Search.search("ᠮᠣᠷᠢ", limit: 1)
      assert is_binary(cursor)

      # Same query + same match mode succeeds
      assert {:ok, %{data: [_]}} = Search.search("ᠮᠣᠷᠢ", limit: 1, cursor: cursor)

      # Different query text is rejected
      assert {:error, :invalid_cursor} = Search.search("ᠮᠣᠷᠢᠨ", limit: 1, cursor: cursor)

      # Different match mode is rejected
      assert {:error, :invalid_cursor} =
               Search.search("ᠮᠣᠷᠢ", match: "prefix", limit: 1, cursor: cursor)

      # API maps mismatched cursor to 400 invalid_cursor
      resp = get(conn, ~p"/api/v1/search", q: "ᠮᠣᠷᠢᠨ", limit: 1, cursor: cursor)
      assert %{"error" => %{"code" => "invalid_cursor"}} = json_response(resp, 400)
    end

    test "morphology_lookup paginates across non-null and null confidences with query-bound cursor",
         %{conn: conn, source: source} do
      {:ok, entry} =
        Lexicon.create_entry(%{
          entry_code: "b4-morph",
          lemma_text: "ᠨᠣᠮ",
          definition_text: "book",
          part_of_speech: "noun",
          source_id: source.id
        })

      lemma = Lexicon.primary_lemma(entry)

      for conf <- ["0.950", "0.700", nil, nil] do
        {:ok, m} =
          Lexicon.add_morphological_form(lemma.id, %{
            form_text: "ᠨᠣᠮᠤᠳ",
            confidence: conf
          })

        {:ok, _} = Lexicon.approve_morphological_form(m.id)
      end

      {:ok, entry} = Lexicon.submit_for_review(entry)
      {:ok, _} = Lexicon.approve_entry(entry)

      p1 = json_response(get(conn, ~p"/api/v1/morphology/lookup", form: "ᠨᠣᠮᠤᠳ", limit: 2), 200)
      assert Enum.map(p1["data"], & &1["confidence"]) == [0.95, 0.7]
      assert p1["meta"]["has_more"] == true
      assert is_binary(p1["meta"]["next_cursor"])

      # Reusing cursor for another inflected form fails with 400
      wrong =
        get(build_conn(), ~p"/api/v1/morphology/lookup",
          form: "ᠮᠣᠷᠢᠳ",
          limit: 2,
          cursor: p1["meta"]["next_cursor"]
        )

      assert %{"error" => %{"code" => "invalid_cursor"}} = json_response(wrong, 400)

      # Page 2 fetches the two NULL-confidence rows cleanly
      p2 =
        json_response(
          get(build_conn(), ~p"/api/v1/morphology/lookup",
            form: "ᠨᠣᠮᠤᠳ",
            limit: 2,
            cursor: p1["meta"]["next_cursor"]
          ),
          200
        )

      assert Enum.map(p2["data"], & &1["confidence"]) == [nil, nil]
      assert p2["meta"]["has_more"] == false
      assert p2["meta"]["next_cursor"] == nil
    end
  end

  describe "Strict MongolianText.validate_script/2" do
    test "rejects mixed scripts while permitting script-native controls, punctuation, and digits" do
      assert MongolianText.validate_script("ᠮᠣᠷᠢ", "Mong") == :ok
      assert MongolianText.validate_script("ᠦᠭᠡ ᠶᠢᠨ 1᠂ 2᠃", "Mong") == :ok
      assert MongolianText.validate_script("морь өдөр үг", "Cyrl") == :ok
      assert MongolianText.validate_script("Mongol-1", "Latn") == :ok

      # Mixed foreign script characters must be rejected
      assert MongolianText.validate_script("ᠮᠣᠷᠢabc", "Mong") == {:error, :invalid_script}
      assert MongolianText.validate_script("ᠮᠣᠷᠢ морь", "Mong") == {:error, :invalid_script}
      assert MongolianText.validate_script("морь horse", "Cyrl") == {:error, :invalid_script}
      assert MongolianText.validate_script("horse ᠮᠣᠷᠢ", "Latn") == {:error, :invalid_script}

      # Pure digits/punctuation without target script letters must be rejected
      assert MongolianText.validate_script("12345", "Mong") == {:error, :invalid_script}
      assert MongolianText.validate_script("12345", "Cyrl") == {:error, :invalid_script}
      assert MongolianText.validate_script("12345", "Latn") == {:error, :invalid_script}
    end
  end
end
