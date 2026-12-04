defmodule Mdictionary.ImportsTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Audit
  alias Mdictionary.Imports
  alias Mdictionary.Imports.Parser
  alias Mdictionary.Lexicon
  alias Mdictionary.Quality
  alias Mdictionary.Sources
  alias Mdictionary.Workers.{CommitImport, ProcessImport}

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, good_source} =
      Sources.create_source(%{
        name: "Import Good Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, bad_source} =
      Sources.create_source(%{
        name: "Import Bad Source",
        source_type: "test",
        license_code: "unknown"
      })

    %{good_source: good_source, bad_source: bad_source}
  end

  test "parses csv json and jsonl fixtures" do
    csv = File.read!(fixture("sample.csv"))
    json = File.read!(fixture("sample.json"))
    jsonl = File.read!(fixture("sample.jsonl"))

    assert {:ok, csv_rows} = Parser.parse(csv, "csv")
    assert length(csv_rows) == 2

    assert {:ok, [%{"lemma_text" => "ᠰᠠᠷᠠ"}]} = Parser.parse(json, "json")
    assert {:ok, jsonl_rows} = Parser.parse(jsonl, "jsonl")
    assert length(jsonl_rows) == 2
  end

  test "csv parser handles RFC 4180 multiline quoted fields and escaped quotes" do
    csv = """
    entry_code,lemma_text,definition_text,part_of_speech
    c-1,"ᠮᠣᠷᠢ","line 1
    line ""2"" with, comma",noun
    """

    assert {:ok, [row]} = Parser.parse(csv, "csv")
    assert row["entry_code"] == "c-1"
    assert row["lemma_text"] == "ᠮᠣᠷᠢ"
    assert row["definition_text"] == "line 1\nline \"2\" with, comma"
    assert row["part_of_speech"] == "noun"
  end

  test "json parser rejects non-object array elements cleanly" do
    assert {:error, {:json_row, 1, "expected object"}} = Parser.parse("[123]", "json")
    assert {:error, {:json_decode, _}} = Parser.parse("\"just a string\"", "json")
  end

  test "rejects unlicensed source", %{bad_source: bad_source} do
    content = File.read!(fixture("sample.jsonl"))

    assert {:error, :missing_or_invalid_source} =
             Imports.create_batch_from_content(content, "jsonl", bad_source.id)
  end

  test "full async pipeline validate -> commit -> submit -> approve", %{good_source: source} do
    content = File.read!(fixture("sample.jsonl"))

    assert {:ok, batch} =
             Imports.create_batch_from_content(content, "jsonl", source.id, name: "t1")

    assert batch.status == "pending"
    assert_enqueued(worker: ProcessImport, args: %{"batch_id" => batch.id})

    assert {:ok, batch} = Imports.process_batch(batch.id)
    assert batch.status == "preview_ready"
    assert batch.stats["valid"] == 2
    assert batch.stats["invalid"] == 0

    assert {:ok, importing} = Imports.enqueue_commit(batch.id, submit_for_review: true)
    assert importing.status == "importing"
    assert_enqueued(worker: CommitImport, args: %{"batch_id" => batch.id})

    # Concurrent / duplicate commit attempt must fail via CAS
    assert {:error, :invalid_status} = Imports.enqueue_commit(batch.id, submit_for_review: true)

    assert {:ok, completed} =
             Imports.commit_batch(batch.id, submit_for_review: true, already_claimed: true)

    assert completed.status == "completed"
    assert completed.stats["imported"] == 2

    # Completed batch cannot be committed again
    assert {:error, :invalid_status} = Imports.commit_batch(batch.id)
    assert Imports.get_batch(batch.id).stats["imported"] == 2

    %{records: imported, meta: meta} =
      Imports.list_batch_records(batch.id, status: "imported", page: 1, per_page: 10)

    assert length(imported) == 2
    assert meta.total == 2
    assert meta.has_more == false

    entry = Lexicon.get_entry!(hd(imported).entry_id)
    assert entry.status == "pending_review"

    assert {:ok, published} = Lexicon.approve_entry(entry)
    assert published.status == "published"

    logs = Audit.list_for_resource("import_batch", batch.id)
    assert Enum.any?(logs, &(&1.action == "import.batch_committed"))
  end

  test "csv marks invalid rows and commits only valid", %{good_source: source} do
    content = File.read!(fixture("sample.csv"))

    assert {:ok, batch} =
             Imports.create_batch_from_content(content, "csv", source.id, auto_process: :sync)

    assert batch.stats["valid"] == 1
    assert batch.stats["invalid"] == 1

    assert {:ok, batch} = Imports.commit_batch(batch.id)
    assert batch.stats["imported"] == 1
  end

  test "detects duplicate entry_code and duplicate lemma_text within the same batch", %{
    good_source: source
  } do
    content =
      Jason.encode!([
        %{
          entry_code: "dup-1",
          lemma_text: "ᠠᠭᠤᠯᠠ",
          definition_text: "mountain",
          part_of_speech: "noun"
        },
        %{
          entry_code: "dup-1",
          lemma_text: "ᠳᠠᠯᠠᠢ",
          definition_text: "sea",
          part_of_speech: "noun"
        },
        %{
          entry_code: "dup-2",
          lemma_text: "ᠠᠭᠤᠯᠠ",
          definition_text: "mountain duplicate",
          part_of_speech: "noun"
        }
      ])

    assert {:ok, batch} =
             Imports.create_batch_from_content(content, "json", source.id, auto_process: :sync)

    assert batch.stats["rows"] == 3
    assert batch.stats["valid"] == 1
    assert batch.stats["invalid"] == 2

    %{records: invalid} = Imports.list_batch_records(batch.id, status: "invalid")
    messages = Enum.map(invalid, & &1.error_message)
    assert Enum.any?(messages, &(&1 =~ "Duplicate entry_code in batch"))
    assert Enum.any?(messages, &(&1 =~ "Duplicate lemma in batch"))
  end

  test "list_batch_records paginates accurately", %{good_source: source} do
    rows =
      for i <- 1..5 do
        %{
          entry_code: "pg-#{i}",
          lemma_text: "ᠮᠣᠷᠢ#{i}",
          definition_text: "def #{i}",
          part_of_speech: "noun"
        }
      end

    {:ok, batch} =
      Imports.create_batch_from_content(Jason.encode!(rows), "json", source.id,
        auto_process: :sync
      )

    page1 = Imports.list_batch_records(batch.id, page: 1, per_page: 2)
    assert Enum.map(page1.records, & &1.row_number) == [1, 2]
    assert page1.meta == %{page: 1, per_page: 2, total: 5, total_pages: 3, has_more: true}

    page3 = Imports.list_batch_records(batch.id, page: 3, per_page: 2)
    assert Enum.map(page3.records, & &1.row_number) == [5]
    assert page3.meta == %{page: 3, per_page: 2, total: 5, total_pages: 3, has_more: false}
  end

  test "quality blocks publish without license", %{bad_source: bad_source} do
    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "qa-bad",
        lemma_text: "ᠠ",
        definition_text: "ᠠ",
        part_of_speech: "noun",
        source_id: bad_source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    assert {:error, {:quality_failed, issues}} = Lexicon.approve_entry(entry)
    assert Enum.any?(issues, &(&1.code == :invalid_source_license))
  end

  test "quality check_import_row requires fields", %{good_source: source} do
    assert {:error, issues} =
             Quality.check_import_row(%{"lemma_text" => ""}, source_id: source.id)

    codes = Enum.map(issues, & &1.code)
    assert :missing_lemma in codes
  end

  defp fixture(name), do: Path.join([__DIR__, "../fixtures/imports", name]) |> Path.expand()
end
