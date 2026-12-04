defmodule Mdictionary.Imports do
  @moduledoc """
  Import batch pipeline: parse → validate → commit drafts → review/publish.

  Supports asynchronous Oban processing (`ProcessImport`, `CommitImport`),
  chunked batch validation / `Repo.insert_all`, CAS status transitions,
  paginated record browsing, and `Phoenix.PubSub` progress broadcasts.
  """

  require Logger
  import Ecto.Query

  alias Ecto.Multi
  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Audit
  alias Mdictionary.Imports.{ImportBatch, ImportRecord, Parser}
  alias Mdictionary.Lexicon
  alias Mdictionary.Quality
  alias Mdictionary.Repo
  alias Mdictionary.Sources
  alias Mdictionary.Workers.{CommitImport, ProcessImport}

  @max_file_bytes 5_000_000
  @insert_chunk_size 1_000
  @commit_chunk_size 200
  @progress_broadcast_every 100
  @processable_statuses ~w(pending preview_ready failed)
  @terminal_cleanup_statuses ~w(completed failed cancelled)
  @default_file_retention_days 7

  def batch_topic(batch_id), do: "import_batch:#{batch_id}"
  def batches_topic, do: "import_batches"

  def upload_dir do
    Application.get_env(:mdictionary, :import_upload_dir) ||
      Path.join(Application.app_dir(:mdictionary, "priv"), "import_uploads")
  end

  @doc """
  Removes uploaded import files on disk for terminal batches (`completed`, `failed`, `cancelled`)
  older than `retention_days` (default 7), clearing `file_path` in the database.
  """
  def cleanup_expired_files(opts \\ []) do
    retention_days = opts |> Keyword.get(:retention_days, @default_file_retention_days) |> max(0)
    now = Keyword.get(opts, :now, DateTime.utc_now())
    cutoff = DateTime.add(now, -retention_days * 86_400, :second)

    expired =
      from(b in ImportBatch,
        where:
          b.status in ^@terminal_cleanup_statuses and
            not is_nil(b.file_path) and
            b.updated_at < ^cutoff,
        order_by: [asc: b.updated_at, asc: b.id]
      )
      |> Repo.all()

    {cleaned, skipped} =
      Enum.reduce(expired, {0, 0}, fn batch, {c_acc, s_acc} ->
        if safe_upload_path?(batch.file_path) do
          case remove_file_if_present(batch.file_path) do
            :ok ->
              from(b in ImportBatch, where: b.id == ^batch.id)
              |> Repo.update_all(set: [file_path: nil])

              {c_acc + 1, s_acc}

            {:error, reason} ->
              Logger.warning(
                "Failed to remove expired import file for batch #{batch.id}: #{inspect(reason)}"
              )

              {c_acc, s_acc + 1}
          end
        else
          Logger.warning("Skipping cleanup for unexpected import path on batch #{batch.id}")
          {c_acc, s_acc + 1}
        end
      end)

    if cleaned > 0 do
      _ =
        Audit.log("import.files_cleaned",
          actor_type: "system",
          resource_type: "import_batch",
          metadata: %{cleaned: cleaned, skipped: skipped, retention_days: retention_days}
        )
    end

    {:ok, %{cleaned: cleaned, skipped: skipped}}
  end

  defp safe_upload_path?(path) when is_binary(path) and path != "" do
    root = upload_dir() |> Path.expand()
    expanded = Path.expand(path)
    String.starts_with?(expanded, root <> "/")
  end

  defp safe_upload_path?(_), do: false

  defp remove_file_if_present(path) do
    case File.rm(path) do
      :ok -> :ok
      {:error, :enoent} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  def list_batches(opts \\ []) do
    limit = opts |> Keyword.get(:limit, 50) |> min(200) |> max(1)

    ImportBatch
    |> order_by([b], desc: b.inserted_at)
    |> limit(^limit)
    |> preload([:source])
    |> Repo.all()
  end

  def get_batch!(id) do
    ImportBatch
    |> where([b], b.id == ^id)
    |> preload([:source, records: ^from(r in ImportRecord, order_by: [asc: r.row_number])])
    |> Repo.one!()
  end

  def get_batch(id) do
    with {:ok, uuid} <- Mdictionary.Validators.cast_uuid(id) do
      ImportBatch
      |> where([b], b.id == ^uuid)
      |> preload([:source])
      |> Repo.one()
    else
      :error -> nil
    end
  end

  @doc """
  Paginate `import_records` for a batch ordered by `row_number`.

  Options: `:page` (default 1), `:per_page` (default 50, max 200), `:status`.
  """
  def list_batch_records(batch_id, opts \\ []) do
    with {:ok, uuid} <- Mdictionary.Validators.cast_uuid(batch_id) do
      page = max(Keyword.get(opts, :page, 1), 1)
      per_page = opts |> Keyword.get(:per_page, 50) |> min(200) |> max(1)
      status = Keyword.get(opts, :status)
      offset = (page - 1) * per_page

      base =
        from(r in ImportRecord, where: r.batch_id == ^uuid)
        |> then(fn q ->
          if status in ImportRecord.statuses(),
            do: where(q, [r], r.status == ^status),
            else: q
        end)

      total = Repo.aggregate(base, :count)

      rows =
        base
        |> order_by([r], asc: r.row_number)
        |> limit(^(per_page + 1))
        |> offset(^offset)
        |> Repo.all()

      has_more = length(rows) > per_page
      records = Enum.take(rows, per_page)

      %{
        records: records,
        meta: %{
          page: page,
          per_page: per_page,
          total: total,
          total_pages: max(ceil(total / per_page), 1),
          has_more: has_more
        }
      }
    else
      :error ->
        %{
          records: [],
          meta: %{page: 1, per_page: 50, total: 0, total_pages: 1, has_more: false}
        }
    end
  end

  def change_batch(%ImportBatch{} = batch, attrs \\ %{}) do
    ImportBatch.changeset(batch, attrs)
  end

  @doc """
  Create a batch from in-memory content.

  Options:
  - `:actor_id` - actor UUID
  - `:name` - batch display name
  - `:auto_process` - `:async` (default, enqueues `ProcessImport` inside DB tx), `:sync`, or `false`
  """
  def create_batch_from_content(content, format, source_id, opts \\ []) do
    with :ok <- validate_source(source_id),
         :ok <- validate_format(format),
         :ok <- validate_content_size(content) do
      actor_id = AuthAdapter.cast_uuid(Keyword.get(opts, :actor_id))
      name = blank_to_default(Keyword.get(opts, :name), default_name(format))
      auto_process = normalize_auto_process(Keyword.get(opts, :auto_process, :async))

      path = persist_content!(content, format)

      multi =
        Multi.new()
        |> Multi.insert(
          :batch,
          ImportBatch.changeset(%ImportBatch{}, %{
            name: name,
            format: format,
            source_id: source_id,
            status: "pending",
            file_path: path,
            created_by: actor_id,
            stats: %{"bytes" => byte_size(content)}
          })
        )
        |> Multi.run(:audit, fn _repo, %{batch: batch} ->
          Audit.log("import.batch_created",
            actor_id: actor_id,
            resource_type: "import_batch",
            resource_id: batch.id,
            metadata: %{format: format, name: name}
          )
        end)

      multi =
        if auto_process == :async do
          Oban.insert(multi, :process_job, fn %{batch: batch} ->
            ProcessImport.new(%{batch_id: batch.id, actor_id: actor_id})
          end)
        else
          multi
        end

      case Repo.transaction(multi) do
        {:ok, %{batch: batch}} ->
          batch = Repo.preload(batch, :source)
          broadcast_batch(batch)

          if auto_process == :sync do
            process_batch(batch.id, actor_id: actor_id)
          else
            {:ok, batch}
          end

        {:error, _step, reason, _} ->
          _ = File.rm(path)
          {:error, reason}
      end
    end
  end

  @doc "Create a batch from an uploaded file path (e.g. LiveView allow_upload)."
  def create_batch_from_file(source_path, format, source_id, opts \\ [])
      when is_binary(source_path) do
    case File.read(source_path) do
      {:ok, content} -> create_batch_from_content(content, format, source_id, opts)
      {:error, reason} -> {:error, {:file_read, reason}}
    end
  end

  @doc "Atomically reset a batch to `pending` and enqueue `ProcessImport`."
  def enqueue_process(batch_id, opts \\ []) do
    actor_id = AuthAdapter.cast_uuid(Keyword.get(opts, :actor_id))
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    with %ImportBatch{} = batch <- get_batch(batch_id) || {:error, :not_found} do
      Multi.new()
      |> Multi.run(:claim, fn repo, _ ->
        {claimed, _} =
          from(b in ImportBatch,
            where: b.id == ^batch.id and b.status in ^@processable_statuses
          )
          |> repo.update_all(set: [status: "pending", updated_at: now])

        case claimed do
          1 -> {:ok, :claimed}
          0 -> {:error, :invalid_status}
        end
      end)
      |> Oban.insert(:process_job, fn _ ->
        ProcessImport.new(%{batch_id: batch.id, actor_id: actor_id})
      end)
      |> Repo.transaction()
      |> case do
        {:ok, _} ->
          updated = get_batch(batch.id)
          broadcast_batch(updated)
          {:ok, updated}

        {:error, _step, reason, _} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Parse file and validate rows into `import_records` using CAS locking,
  batch prefetch, and `insert_all`.

  Options:
  - `:actor_id` - actor UUID
  - `:allow_validating` - allow resuming `"validating"` on Oban retry (default `false`)
  - `:fail_on_exception` - mark batch `"failed"` on unexpected exceptions (default `true`)
  """
  def process_batch(batch_id, opts \\ []) do
    actor_id = AuthAdapter.cast_uuid(Keyword.get(opts, :actor_id))
    allow_validating? = Keyword.get(opts, :allow_validating, false) == true
    fail_on_exception? = Keyword.get(opts, :fail_on_exception, true) == true

    with {:ok, batch} <- claim_for_process(batch_id, allow_validating?) do
      do_process_batch(batch, actor_id, fail_on_exception?)
    end
  end

  defp claim_for_process(batch_id, allow_validating?) do
    with {:ok, uuid} <- Mdictionary.Validators.cast_uuid(batch_id) do
      allowed =
        if allow_validating?,
          do: ["validating" | @processable_statuses],
          else: @processable_statuses

      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      {claimed, _} =
        from(b in ImportBatch, where: b.id == ^uuid and b.status in ^allowed)
        |> Repo.update_all(set: [status: "validating", updated_at: now])

      case claimed do
        1 ->
          updated = get_batch(uuid)
          broadcast_batch(updated)
          {:ok, updated}

        0 ->
          if Repo.exists?(from(b in ImportBatch, where: b.id == ^uuid)),
            do: {:error, :invalid_status},
            else: {:error, :not_found}
      end
    else
      :error -> {:error, :not_found}
    end
  end

  defp do_process_batch(batch, actor_id, fail_on_exception?) do
    with {:ok, content} <- read_batch_file(batch),
         {:ok, rows} <- Parser.parse(content, batch.format) do
      checked = Quality.check_import_rows(rows, source_id: batch.source_id)
      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      {record_maps, valid, invalid} =
        Enum.reduce(checked, {[], 0, 0}, fn {row_number, payload, result}, {acc, v, i} ->
          {status, error} =
            case result do
              :ok ->
                {"valid", nil}

              {:error, issues} ->
                {"invalid", issues |> Enum.map(& &1.message) |> Enum.join("; ")}
            end

          record_map = %{
            id: Ecto.UUID.generate(),
            batch_id: batch.id,
            row_number: row_number,
            payload: payload,
            status: status,
            error_message: error,
            inserted_at: now
          }

          if status == "valid",
            do: {[record_map | acc], v + 1, i},
            else: {[record_map | acc], v, i + 1}
        end)

      record_maps = Enum.reverse(record_maps)

      stats =
        (batch.stats || %{})
        |> Map.delete("error")
        |> Map.merge(%{
          "rows" => length(rows),
          "valid" => valid,
          "invalid" => invalid
        })

      Repo.transaction(fn ->
        from(r in ImportRecord, where: r.batch_id == ^batch.id) |> Repo.delete_all()

        record_maps
        |> Enum.chunk_every(@insert_chunk_size)
        |> Enum.each(fn chunk ->
          Repo.insert_all(ImportRecord, chunk)
        end)

        {:ok, updated} =
          batch
          |> ImportBatch.changeset(%{status: "preview_ready", stats: stats})
          |> Repo.update()

        _ =
          Audit.log("import.batch_validated",
            actor_id: actor_id,
            resource_type: "import_batch",
            resource_id: updated.id,
            metadata: stats
          )

        Repo.preload(updated, :source)
      end)
      |> case do
        {:ok, updated} ->
          broadcast_batch(updated)
          {:ok, updated}

        {:error, reason} ->
          Logger.error(
            "Import validation transaction failed for batch #{batch.id}: #{inspect(reason)}"
          )

          if fail_on_exception?, do: fail_batch(batch, "Validation failed due to internal error")
          {:error, :validation_failed}
      end
    else
      {:error, reason} ->
        # Parse / missing-file failures are deterministic; mark failed immediately.
        Logger.warning("Import parse failed for batch #{batch.id}: #{inspect(reason)}")
        fail_batch(batch, public_parse_error(reason))
        {:error, {:permanent, reason}}
    end
  rescue
    e ->
      Logger.error(
        "Import validation crashed for batch #{batch.id}: #{Exception.format(:error, e, __STACKTRACE__)}"
      )

      if fail_on_exception?, do: fail_batch(batch, "Validation failed due to internal error")
      {:error, :validation_failed}
  end

  @doc """
  Atomically claim a `"preview_ready"` batch (`-> "importing"`) and enqueue `CommitImport`.

  Options: `:submit_for_review` (default false), `:actor_id`.
  """
  def enqueue_commit(batch_id, opts \\ []) do
    actor_id = AuthAdapter.cast_uuid(Keyword.get(opts, :actor_id))
    submit? = Keyword.get(opts, :submit_for_review, false) == true

    with %ImportBatch{} = batch <- get_batch(batch_id) || {:error, :not_found},
         :ok <- ensure_publishable_source(batch.source) do
      now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

      Multi.new()
      |> Multi.run(:claim, fn repo, _ ->
        {claimed, _} =
          from(b in ImportBatch, where: b.id == ^batch.id and b.status == "preview_ready")
          |> repo.update_all(set: [status: "importing", updated_at: now])

        case claimed do
          1 -> {:ok, :claimed}
          0 -> {:error, :invalid_status}
        end
      end)
      |> Oban.insert(:commit_job, fn _ ->
        CommitImport.new(%{
          batch_id: batch.id,
          actor_id: actor_id,
          submit_for_review: submit?
        })
      end)
      |> Repo.transaction()
      |> case do
        {:ok, _} ->
          updated = get_batch(batch.id)
          broadcast_batch(updated)
          {:ok, updated}

        {:error, _step, reason, _} ->
          {:error, reason}
      end
    end
  end

  @doc """
  Commit valid rows as draft (or pending_review) entries linked to the batch source.

  Options:
  - `:submit_for_review` (default `false`)
  - `:actor_id`
  - `:already_claimed` (default `false`; set `true` by `CommitImport` after `enqueue_commit/2`)
  - `:fail_on_exception` (default `true`; set `false` on intermediate Oban retries so
    the batch stays `"importing"` and resumes remaining `"valid"` rows)
  """
  def commit_batch(batch_id, opts \\ []) do
    actor_id = AuthAdapter.cast_uuid(Keyword.get(opts, :actor_id))
    submit? = Keyword.get(opts, :submit_for_review, false) == true
    already_claimed? = Keyword.get(opts, :already_claimed, false) == true
    fail_on_exception? = Keyword.get(opts, :fail_on_exception, true) == true

    with %ImportBatch{} = batch <- get_batch(batch_id) || {:error, :not_found},
         :ok <- ensure_publishable_source(batch.source),
         {:ok, claimed_batch} <- claim_for_commit(batch, already_claimed?) do
      do_commit_batch(claimed_batch, actor_id, submit?, fail_on_exception?)
    end
  end

  defp claim_for_commit(%ImportBatch{status: "importing"} = batch, true) do
    {:ok, batch}
  end

  defp claim_for_commit(%ImportBatch{}, true) do
    {:error, :invalid_status}
  end

  defp claim_for_commit(%ImportBatch{id: batch_id}, false) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    # Atomically claim the batch so concurrent callers cannot double-commit.
    {claimed, _} =
      from(b in ImportBatch, where: b.id == ^batch_id and b.status == "preview_ready")
      |> Repo.update_all(set: [status: "importing", updated_at: now])

    case claimed do
      1 ->
        updated = get_batch(batch_id)
        broadcast_batch(updated)
        {:ok, updated}

      0 ->
        {:error, :invalid_status}
    end
  end

  defp do_commit_batch(batch, actor_id, submit?, fail_on_exception?) do
    pos_map = ensure_batch_parts_of_speech(batch.id)
    initial_counts = record_status_counts(batch.id)

    process_valid_chunks(
      batch,
      0,
      Map.get(initial_counts, "imported", 0),
      Map.get(initial_counts, "error", 0),
      pos_map,
      actor_id,
      submit?
    )

    counts = record_status_counts(batch.id)

    stats =
      (batch.stats || %{})
      |> Map.delete("error")
      |> Map.merge(%{
        "imported" => Map.get(counts, "imported", 0),
        "import_errors" => Map.get(counts, "error", 0)
      })

    {:ok, updated} = update_batch_status(batch, "completed", stats)

    _ =
      Audit.log("import.batch_committed",
        actor_id: actor_id,
        resource_type: "import_batch",
        resource_id: updated.id,
        metadata: stats
      )

    {:ok, updated}
  rescue
    e ->
      Logger.error(
        "Import commit crashed for batch #{batch.id}: #{Exception.format(:error, e, __STACKTRACE__)}"
      )

      if fail_on_exception?, do: fail_batch(batch, "Import commit failed due to internal error")
      {:error, :commit_failed}
  end

  defp record_status_counts(batch_id) do
    from(r in ImportRecord,
      where: r.batch_id == ^batch_id,
      group_by: r.status,
      select: {r.status, count(r.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  defp ensure_batch_parts_of_speech(batch_id) do
    from(r in ImportRecord,
      where: r.batch_id == ^batch_id and r.status == "valid",
      select: fragment("DISTINCT ?->>'part_of_speech'", r.payload)
    )
    |> Repo.all()
    |> Enum.filter(&(is_binary(&1) and &1 != ""))
    |> Map.new(fn code ->
      {code, Lexicon.ensure_part_of_speech!(code).id}
    end)
  end

  defp process_valid_chunks(batch, last_row, ok_count, err_count, pos_map, actor_id, submit?) do
    chunk =
      from(r in ImportRecord,
        where: r.batch_id == ^batch.id and r.status == "valid" and r.row_number > ^last_row,
        order_by: [asc: r.row_number],
        limit: @commit_chunk_size
      )
      |> Repo.all()

    case chunk do
      [] ->
        :ok

      records ->
        {next_ok, next_err} =
          Enum.reduce(records, {ok_count, err_count}, fn record, {ok_n, err_n} ->
            {next_ok_n, next_err_n} =
              case commit_single_record(batch, record, pos_map, actor_id, submit?) do
                :ok -> {ok_n + 1, err_n}
                :error -> {ok_n, err_n + 1}
              end

            total_done = next_ok_n + next_err_n

            if rem(total_done, @progress_broadcast_every) == 0 do
              broadcast_progress(batch, next_ok_n, next_err_n)
            end

            {next_ok_n, next_err_n}
          end)

        next_last_row = List.last(records).row_number
        process_valid_chunks(batch, next_last_row, next_ok, next_err, pos_map, actor_id, submit?)
    end
  end

  defp commit_single_record(batch, record, pos_map, actor_id, submit?) do
    pos_code = Map.get(record.payload, "part_of_speech")
    pos_id = if is_binary(pos_code), do: Map.get(pos_map, pos_code)

    attrs =
      record.payload
      |> Map.put("source_id", batch.source_id)
      |> maybe_put_pos_id(pos_id)
      |> maybe_generate_entry_code(batch.id, record.row_number)

    case Lexicon.create_entry(attrs,
           actor_id: actor_id,
           preload: false,
           submit_for_review: submit?
         ) do
      {:ok, entry} ->
        from(r in ImportRecord, where: r.id == ^record.id)
        |> Repo.update_all(set: [status: "imported", entry_id: entry.id])

        :ok

      {:error, %Ecto.Changeset{} = changeset} ->
        msg =
          changeset.errors
          |> Enum.map(fn {k, {m, _}} -> "#{k} #{m}" end)
          |> Enum.join("; ")

        from(r in ImportRecord, where: r.id == ^record.id)
        |> Repo.update_all(set: [status: "error", error_message: msg])

        :error

      {:error, _reason} ->
        from(r in ImportRecord, where: r.id == ^record.id)
        |> Repo.update_all(set: [status: "error", error_message: "failed to create entry"])

        :error
    end
  end

  defp maybe_put_pos_id(attrs, nil), do: attrs
  defp maybe_put_pos_id(attrs, pos_id), do: Map.put(attrs, "part_of_speech_id", pos_id)

  defp broadcast_progress(batch, imported_so_far, errors_so_far) do
    stats =
      (batch.stats || %{})
      |> Map.put("imported", imported_so_far)
      |> Map.put("import_errors", errors_so_far)

    broadcast_batch(%{batch | stats: stats})
  end

  defp update_batch_status(batch, status, stats) do
    batch
    |> ImportBatch.changeset(%{status: status, stats: stats})
    |> Repo.update()
    |> case do
      {:ok, updated} ->
        updated = Repo.preload(updated, :source)
        broadcast_batch(updated)
        {:ok, updated}

      other ->
        other
    end
  end

  defp fail_batch(batch, public_message) do
    stats = Map.put(batch.stats || %{}, "error", public_message)
    _ = update_batch_status(batch, "failed", stats)
    :ok
  end

  defp public_parse_error(:empty_file), do: "Import file is empty"
  defp public_parse_error(:missing_file), do: "Import file is missing"
  defp public_parse_error({:file_read, _}), do: "Unable to read import file"
  defp public_parse_error({:csv_parse, _}), do: "Malformed CSV syntax"
  defp public_parse_error({:json_decode, _}), do: "Malformed JSON payload"
  defp public_parse_error({:json_row, idx, msg}), do: "Invalid JSON item at row #{idx}: #{msg}"
  defp public_parse_error({:jsonl_row, idx, _}), do: "Invalid JSONL object at line #{idx}"
  defp public_parse_error(_), do: "Import parsing failed"

  defp broadcast_batch(%ImportBatch{} = batch) do
    Phoenix.PubSub.broadcast(
      Mdictionary.PubSub,
      batch_topic(batch.id),
      {:import_batch_updated, batch}
    )

    Phoenix.PubSub.broadcast(Mdictionary.PubSub, batches_topic(), {:import_batch_updated, batch})
    :ok
  end

  defp normalize_auto_process(true), do: :async
  defp normalize_auto_process(:async), do: :async
  defp normalize_auto_process(:sync), do: :sync
  defp normalize_auto_process(_), do: false

  defp ensure_publishable_source(source) do
    if source && Sources.LexiconSource.publishable?(source) do
      :ok
    else
      {:error, :missing_or_invalid_source}
    end
  end

  defp validate_source(source_id) do
    case Sources.get_source(source_id) do
      nil ->
        {:error, :missing_source}

      source ->
        ensure_publishable_source(source)
    end
  end

  defp validate_format(format) when format in ["csv", "json", "jsonl"], do: :ok
  defp validate_format(_), do: {:error, :unsupported_format}

  defp validate_content_size(content) when byte_size(content) == 0, do: {:error, :empty_file}

  defp validate_content_size(content) when byte_size(content) > @max_file_bytes,
    do: {:error, :file_too_large}

  defp validate_content_size(_), do: :ok

  defp persist_content!(content, format) do
    dir = upload_dir()
    File.mkdir_p!(dir)
    name = "#{Ecto.UUID.generate()}.#{format}"
    path = Path.join(dir, name)
    File.write!(path, content)
    path
  end

  defp read_batch_file(%ImportBatch{file_path: path}) when is_binary(path) do
    case File.read(path) do
      {:ok, content} -> {:ok, content}
      {:error, reason} -> {:error, {:file_read, reason}}
    end
  end

  defp read_batch_file(_), do: {:error, :missing_file}

  defp default_name(format) do
    "import-#{format}-#{DateTime.utc_now() |> DateTime.to_iso8601()}"
  end

  defp blank_to_default(val, default) when val in [nil, ""], do: default
  defp blank_to_default(val, _default), do: val

  defp maybe_generate_entry_code(attrs, batch_id, row_number) do
    case Map.get(attrs, "entry_code") do
      code when is_binary(code) and code != "" ->
        attrs

      _ ->
        short = String.slice(batch_id, 0, 8)
        Map.put(attrs, "entry_code", "imp-#{short}-#{row_number}")
    end
  end
end
