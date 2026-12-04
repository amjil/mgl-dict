defmodule MdictionaryWeb.Admin.EntryIndexLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Lexicon
  alias MdictionaryWeb.MnLabels

  @per_page 24

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "ᠦᠭᠡᠰ",
       q: "",
       status: "",
       entries: [],
       meta: %{page: 1, per_page: @per_page, total: 0, total_pages: 1, has_more: false}
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.trim()
    status = params |> Map.get("status", "") |> to_string()
    page = parse_page(Map.get(params, "page"))

    %{entries: entries, meta: meta} =
      Lexicon.list_entries_paginated(
        q: q,
        status: if(status == "", do: nil, else: status),
        page: page,
        per_page: @per_page
      )

    {:noreply, assign(socket, q: q, status: status, entries: entries, meta: meta)}
  end

  @impl true
  def handle_event("filter", %{"filter" => params}, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.trim()
    status = params |> Map.get("status", "") |> to_string()

    {:noreply, push_patch(socket, to: filter_path(q, status, 1))}
  end

  def handle_event("clear_filters", _params, socket) do
    {:noreply, push_patch(socket, to: ~p"/admin/entries")}
  end

  def handle_event("page", %{"page" => page_str}, socket) do
    page = parse_page(page_str)
    {:noreply, push_patch(socket, to: filter_path(socket.assigns.q, socket.assigns.status, page))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:entries} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠦᠭᠡᠰ ᠦᠨ ᠵᠢᠭᠰᠠᠭᠠᠯᠲᠠ</h1>
        <div class="mn-admin-actions">
          <.link navigate={~p"/admin/entries/new"} class="mn-btn mn-btn-primary">
            ᠰᠢᠨ᠎ᠡ ᠦᠭᠡ
          </.link>
        </div>
      </header>

      <form
        id="entry-search-form"
        phx-change="filter"
        phx-submit="filter"
        class="mn-panel mn-panel--soft"
      >
        <div class="mn-field">
          <label for="entry-search-q">ᠬᠠᠶᠢᠬᠤ</label>
          <input
            id="entry-search-q"
            type="text"
            name="filter[q]"
            value={@q}
            phx-debounce="300"
            class="mn-input"
            data-mgl-ime
            autocomplete="off"
          />
        </div>

        <div class="mn-field">
          <label>ᠲᠥᠯᠥᠪ</label>
          <.mn_select
            id={"entry-status-filter-#{@status}"}
            name="filter[status]"
            value={@status}
            options={MnLabels.entry_status_options()}
          />
        </div>

        <div class="mn-admin-actions">
          <button type="submit" class="mn-btn mn-btn-primary">ᠬᠠᠶᠢᠬᠤ</button>
          <button
            :if={@q != "" or @status != ""}
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="clear_filters"
          >
            ᠴᠡᠪᠡᠷᠯᠡᠬᠦ
          </button>
        </div>
      </form>

      <div :if={@entries == []} class="mn-empty">ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <article :for={entry <- @entries} class="mn-entry-card">
        <% definition = primary_definition(entry) %>
        <div class="mn-card-head">{primary_lemma(entry) || "—"}</div>

        <div class="mn-card-meta">
          <.mn_status_badge status={entry.status} kind={:entry} />
          <span :if={definition && definition.part_of_speech} class="mn-badge">
            {MnLabels.pos_label(definition.part_of_speech)}
          </span>
        </div>

        <p :if={definition} class="mn-card-body">
          {truncate(definition.definition_text, 64)}
        </p>

        <div class="mn-card-meta">
          <span class="mn-upright">{entry.entry_code}</span>
        </div>

        <div class="mn-admin-actions">
          <.link navigate={~p"/admin/entries/#{entry.id}"} class="mn-btn">
            ᠵᠠᠰᠠᠬᠤ
          </.link>
        </div>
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

  defp filter_path(q, status, page) do
    params =
      %{}
      |> then(&if(q != "", do: Map.put(&1, "q", q), else: &1))
      |> then(&if(status != "", do: Map.put(&1, "status", status), else: &1))
      |> then(&if(page > 1, do: Map.put(&1, "page", page), else: &1))

    ~p"/admin/entries?#{params}"
  end

  defp parse_page(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, _} when n > 0 -> n
      _ -> 1
    end
  end

  defp parse_page(val) when is_integer(val) and val > 0, do: val
  defp parse_page(_), do: 1

  defp primary_lemma(entry) do
    case Lexicon.primary_lemma(entry) do
      nil -> nil
      lemma -> lemma.lemma_text
    end
  end

  defp primary_definition(entry) do
    Enum.min_by(entry.definitions || [], & &1.sense_number, fn -> nil end)
  end

  defp truncate(text, max) when is_binary(text) do
    if String.length(text) <= max, do: text, else: String.slice(text, 0, max) <> "…"
  end

  defp truncate(_, _), do: nil
end
