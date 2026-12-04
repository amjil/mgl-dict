defmodule MdictionaryWeb.Admin.QualityLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Accounts.AdminIdentities
  alias Mdictionary.Audit
  alias Mdictionary.Quality
  alias Mdictionary.Search.Indexer
  alias MdictionaryWeb.MnLabels

  @audit_per_page 20

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Mdictionary.PubSub, Indexer.topic())
    end

    {:ok,
     assign(socket,
       page_title: "ᠴᠢᠨᠠᠷ",
       index_stats: Indexer.stats(),
       duplicates: Quality.list_exact_lemma_duplicates(limit: 50),
       action_filter: "",
       audits: [],
       actor_labels: %{},
       audit_meta: %{
         page: 1,
         per_page: @audit_per_page,
         total: 0,
         total_pages: 1,
         has_more: false
       }
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    action = params |> Map.get("action", "") |> to_string()
    page = parse_page(Map.get(params, "page"))

    %{logs: logs, meta: meta} =
      Audit.list_logs_paginated(
        action: if(action == "", do: nil, else: action),
        page: page,
        per_page: @audit_per_page
      )

    actor_labels = logs |> Enum.map(& &1.actor_id) |> AdminIdentities.actor_labels()

    {:noreply,
     assign(socket,
       action_filter: action,
       audits: logs,
       audit_meta: meta,
       actor_labels: actor_labels
     )}
  end

  @impl true
  def handle_info({:search_index_rebuilt, stats}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ ᠰᠢᠨᠡᠴᠢᠯᠡᠭᠳᠡᠯ᠎ᠡ")
     |> assign(index_stats: stats)
     |> reload_audits()}
  end

  @impl true
  def handle_event("rebuild_index", _params, socket) do
    case Indexer.enqueue_rebuild_all(actor_id: socket.assigns[:current_user_id]) do
      {:ok, _job} ->
        {:noreply, put_flash(socket, :info, "ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ ᠰᠢᠨᠡᠴᠢᠯᠡᠬᠦ ᠳᠠᠷᠠᠭᠠᠯᠠᠯ ᠳᠤ ᠣᠷᠣᠯ᠎ᠠ")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "ᠰᠢᠨᠡᠴᠢᠯᠡᠵᠦ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  def handle_event("filter_audit", %{"action" => action}, socket) do
    {:noreply, push_patch(socket, to: audit_path(action, 1))}
  end

  def handle_event("page", %{"page" => page_str}, socket) do
    page = parse_page(page_str)
    {:noreply, push_patch(socket, to: audit_path(socket.assigns.action_filter, page))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:quality} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠴᠢᠨᠠᠷ ᠪᠠ ᠬᠢᠨᠠᠯᠲᠠ</h1>
        <p class="mn-subtitle">ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ᠂ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ ᠦᠭᠡᠰ᠂ ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</p>
      </header>

      <%!-- Search index health & rebuild --%>
      <section class="mn-panel mn-panel--tint">
        <h2 class="mn-h2">ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ</h2>

        <div class="mn-stat-grid">
          <div class="mn-stat-card mn-stat-card--static">
            <span class="mn-stat-label">ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ ᠦᠭᠡ</span>
            <span class="mn-stat-value mn-upright">{@index_stats.published_entries}</span>
          </div>
          <div class="mn-stat-card mn-stat-card--static">
            <span class="mn-stat-label">ᠵᠠᠭᠠᠭᠴᠢ ᠳᠤ ᠣᠷᠤᠭᠰᠠᠨ</span>
            <span class="mn-stat-value mn-upright">{@index_stats.indexed_entries}</span>
          </div>
          <div class="mn-stat-card mn-stat-card--static">
            <span class="mn-stat-label">ᠵᠠᠭᠠᠭᠴᠢ ᠶᠢᠨ ᠪᠦᠷᠢᠳᠬᠡᠯ</span>
            <span class="mn-stat-value mn-upright">{@index_stats.document_count}</span>
          </div>
        </div>

        <div class="mn-admin-actions">
          <button
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="rebuild_index"
            data-confirm="ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠵᠠᠭᠠᠭᠴᠢ ᠶᠢ ᠳᠠᠬᠢᠨ ᠪᠠᠶᠢᠭᠤᠯᠬᠤ ᠤᠤ᠃"
          >
            ᠳᠠᠬᠢᠨ ᠪᠠᠶᠢᠭᠤᠯᠬᠤ
          </button>
        </div>
      </section>

      <%!-- Duplicate lemmas with direct links to entries --%>
      <section class="mn-panel mn-panel--soft">
        <h2 class="mn-h2">ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ ᠦᠭᠡᠰ</h2>

        <div :if={@duplicates == []} class="mn-empty">ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

        <article :for={dup <- @duplicates} class="mn-entry-card">
          <div class="mn-card-head">{dup.lemma_text}</div>
          <div class="mn-card-meta">
            <span class="mn-badge mn-upright">×{dup.count}</span>
            <span class="mn-badge">{MnLabels.language_label(dup.language_code)}</span>
            <span class="mn-badge">{MnLabels.script_label(dup.script_code)}</span>
          </div>
          <div class="mn-admin-actions">
            <.link
              :for={e <- dup.entries}
              navigate={~p"/admin/entries/#{e.entry_id}"}
              class="mn-btn"
            >
              <span class="mn-upright">{e.entry_code}</span>
              <.mn_status_badge status={e.status} kind={:entry} />
            </.link>
          </div>
        </article>
      </section>

      <%!-- Filterable & paginated audit log --%>
      <section class="mn-panel">
        <h2 class="mn-h2">ᠦᠢᠯᠡᠳᠦᠯ ᠦᠨ ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</h2>

        <form phx-change="filter_audit" class="mn-field">
          <label>ᠦᠢᠯᠡᠳᠦᠯ ᠰᠢᠭᠦᠬᠦ</label>
          <.mn_select
            id={"audit-action-filter-#{@action_filter}"}
            name="action"
            value={@action_filter}
            options={MnLabels.audit_action_options()}
          />
        </form>

        <div :if={@audits == []} class="mn-empty">ᠲᠡᠮᠳᠡᠭᠯᠡᠯ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

        <article :for={log <- @audits} class="mn-entry-card">
          <div class="mn-card-head">{MnLabels.audit_action(log.action)}</div>
          <div class="mn-card-meta">
            <span :if={log.resource_type} class="mn-badge">
              {MnLabels.resource_type(log.resource_type)}
            </span>
            <span :if={log.resource_id} class="mn-upright">
              {String.slice(to_string(log.resource_id), 0, 8)}
            </span>
          </div>
          <div class="mn-card-meta">
            <span :if={log.actor_id} class="mn-upright">
              @{Map.get(@actor_labels, log.actor_id) || String.slice(to_string(log.actor_id), 0, 8)}
            </span>
            <span class="mn-upright">{Calendar.strftime(log.inserted_at, "%Y-%m-%d %H:%M")}</span>
          </div>
        </article>
      </section>

      <.mn_pagination
        page={@audit_meta.page}
        total_pages={@audit_meta.total_pages}
        total={@audit_meta.total}
        has_more={@audit_meta.has_more}
      />
    </.mn_shell>
    """
  end

  defp reload_audits(socket) do
    %{logs: logs, meta: meta} =
      Audit.list_logs_paginated(
        action:
          if(socket.assigns.action_filter == "", do: nil, else: socket.assigns.action_filter),
        page: socket.assigns.audit_meta.page,
        per_page: @audit_per_page
      )

    actor_labels = logs |> Enum.map(& &1.actor_id) |> AdminIdentities.actor_labels()

    assign(socket, audits: logs, audit_meta: meta, actor_labels: actor_labels)
  end

  defp audit_path(action, page) do
    params =
      %{}
      |> then(&if(action != "", do: Map.put(&1, "action", action), else: &1))
      |> then(&if(page > 1, do: Map.put(&1, "page", page), else: &1))

    ~p"/admin/quality?#{params}"
  end

  defp parse_page(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, _} when n > 0 -> n
      _ -> 1
    end
  end

  defp parse_page(val) when is_integer(val) and val > 0, do: val
  defp parse_page(_), do: 1
end
