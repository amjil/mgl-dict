defmodule MdictionaryWeb.Admin.ImportShowLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Imports
  alias MdictionaryWeb.MnLabels

  @per_page 50

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Imports.get_batch(id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
         |> push_navigate(to: ~p"/admin/imports")}

      batch ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(Mdictionary.PubSub, Imports.batch_topic(batch.id))
        end

        %{records: records, meta: meta} =
          Imports.list_batch_records(batch.id, page: 1, per_page: @per_page)

        {:ok,
         assign(socket,
           page_title: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ",
           batch: batch,
           records: records,
           meta: meta,
           status_filter: ""
         )}
    end
  end

  @impl true
  def handle_info({:import_batch_updated, batch}, socket) do
    %{records: records, meta: meta} =
      Imports.list_batch_records(batch.id,
        page: socket.assigns.meta.page,
        per_page: @per_page,
        status: blank_nil(socket.assigns.status_filter)
      )

    {:noreply, assign(socket, batch: batch, records: records, meta: meta)}
  end

  @impl true
  def handle_event("revalidate", _params, socket) do
    case Imports.enqueue_process(socket.assigns.batch.id,
           actor_id: socket.assigns[:current_user_id]
         ) do
      {:ok, batch} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠳᠠᠬᠢᠨ ᠰᠢᠯᠭᠠᠯᠲᠠ ᠳᠠᠷᠠᠭᠠᠯᠠᠯ ᠳᠤ ᠣᠷᠣᠯ᠎ᠠ")
         |> assign(batch: batch)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, MnLabels.import_error(reason))}
    end
  end

  def handle_event("commit", _params, socket) do
    case Imports.enqueue_commit(socket.assigns.batch.id,
           actor_id: socket.assigns[:current_user_id],
           submit_for_review: false
         ) do
      {:ok, batch} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠡᠬᠢᠯᠡᠯ᠎ᠡ")
         |> assign(batch: batch)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, MnLabels.import_error(reason))}
    end
  end

  def handle_event("commit_submit", _params, socket) do
    case Imports.enqueue_commit(socket.assigns.batch.id,
           actor_id: socket.assigns[:current_user_id],
           submit_for_review: true
         ) do
      {:ok, batch} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠣᠷᠤᠭᠤᠯᠵᠤ ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠬᠦ ᠡᠬᠢᠯᠡᠯ᠎ᠡ")
         |> assign(batch: batch)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, MnLabels.import_error(reason))}
    end
  end

  def handle_event("page", %{"page" => page_str}, socket) do
    page =
      case Integer.parse(page_str) do
        {n, _} when n > 0 -> n
        _ -> 1
      end

    %{records: records, meta: meta} =
      Imports.list_batch_records(socket.assigns.batch.id,
        page: page,
        per_page: @per_page,
        status: blank_nil(socket.assigns.status_filter)
      )

    {:noreply, assign(socket, records: records, meta: meta)}
  end

  def handle_event("filter_status", %{"status" => status}, socket) do
    %{records: records, meta: meta} =
      Imports.list_batch_records(socket.assigns.batch.id,
        page: 1,
        per_page: @per_page,
        status: blank_nil(status)
      )

    {:noreply, assign(socket, status_filter: status, records: records, meta: meta)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:imports} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">{@batch.name}</h1>

        <div class="mn-card-meta">
          <.mn_status_badge status={@batch.status} kind={:import} />
          <span class="mn-badge mn-upright">{String.upcase(@batch.format)}</span>
          <span :if={@batch.source} class="mn-badge">{@batch.source.name}</span>
        </div>

        <div class="mn-card-meta">
          <span>ᠪᠦᠭᠦᠳᠡ</span>
          <span class="mn-upright">{@batch.stats["rows"] || 0}</span>
          <span>· ᠵᠥᠪ</span>
          <span class="mn-upright">{@batch.stats["valid"] || 0}</span>
          <span>· ᠪᠤᠷᠤᠭᠤ</span>
          <span class="mn-upright">{@batch.stats["invalid"] || 0}</span>
          <span>· ᠣᠷᠤᠭᠰᠠᠨ</span>
          <span class="mn-upright">{@batch.stats["imported"] || 0}</span>
          <span>· ᠠᠯᠳᠠᠭ᠎ᠠ</span>
          <span class="mn-upright">{@batch.stats["import_errors"] || 0}</span>
        </div>

        <div :if={@batch.stats["error"]} class="mn-quality-box mn-quality-box--warn">
          <span>{MnLabels.import_batch_error(@batch.stats["error"])}</span>
        </div>

        <div class="mn-admin-actions">
          <button
            :if={@batch.status in ["pending", "preview_ready", "failed"]}
            type="button"
            class="mn-btn"
            phx-click="revalidate"
          >
            ᠳᠠᠬᠢᠨ ᠰᠢᠯᠭᠠᠬᠤ
          </button>
          <button
            :if={@batch.status == "preview_ready"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="commit"
          >
            ᠨᠣᠣᠷᠣᠭ ᠪᠣᠯᠭᠠᠨ ᠣᠷᠤᠭᠤᠯᠬᠤ
          </button>
          <button
            :if={@batch.status == "preview_ready"}
            type="button"
            class="mn-btn mn-btn-purple"
            phx-click="commit_submit"
          >
            ᠣᠷᠤᠭᠤᠯᠵᠤ ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠬᠦ
          </button>
          <.link navigate={~p"/admin/imports"} class="mn-btn">ᠪᠤᠴᠠᠬᠤ</.link>
        </div>
      </header>

      <form phx-change="filter_status" class="mn-panel mn-panel--soft">
        <div class="mn-field">
          <label>ᠲᠥᠯᠥᠪ ᠰᠢᠭᠦᠬᠦ</label>
          <.mn_select
            id={"import-record-status-filter-#{@status_filter}"}
            name="status"
            value={@status_filter}
            options={MnLabels.record_status_options()}
          />
        </div>
      </form>

      <div :if={@records == []} class="mn-empty">
        {if @batch.status in ["pending", "validating"],
          do: "ᠠᠷᠤ ᠳᠤ ᠰᠢᠯᠭᠠᠵᠤ ᠪᠤᠢ…",
          else: "ᠪᠦᠷᠢᠳᠬᠡᠯ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ"}
      </div>

      <article :for={r <- @records} class="mn-entry-card">
        <div class="mn-card-meta">
          <span class="mn-upright">#{r.row_number}</span>
          <.mn_status_badge status={r.status} kind={:record} />
        </div>

        <div class="mn-card-head">{r.payload["lemma_text"] || "—"}</div>

        <div :if={r.payload["definition_text"]} class="mn-card-body">
          {r.payload["definition_text"]}
        </div>

        <div :if={r.error_message} class="mn-field-error">
          {MnLabels.import_record_error(r.error_message)}
        </div>

        <.link :if={r.entry_id} navigate={~p"/admin/entries/#{r.entry_id}"} class="mn-btn">
          ᠦᠭᠡ ᠨᠡᠭᠡᠭᠡᠬᠦ
        </.link>
      </article>

      <.mn_pagination
        page={@meta.page}
        total_pages={@meta.total_pages}
        total={@meta.total}
        has_more={@meta.has_more}
      />
    </.mn_shell>
    """
  end

  defp blank_nil(""), do: nil
  defp blank_nil(val), do: val
end
