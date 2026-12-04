defmodule MdictionaryWeb.Admin.ReviewLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Lexicon
  alias Mdictionary.Quality
  alias Mdictionary.Sources.LexiconSource
  alias MdictionaryWeb.MnLabels

  @per_page 16

  @impl true
  def mount(_params, _session, socket) do
    can_manage =
      AuthAdapter.authorize_scopes(socket.assigns[:current_scopes] || [], "dictionary:manage") ==
        :ok

    {:ok,
     assign(socket,
       page_title: "ᠰᠢᠨᠵᠢᠯᠭᠡ",
       status: "pending",
       page: 1,
       can_manage: can_manage,
       items: [],
       comments: %{},
       meta: %{page: 1, per_page: @per_page, total: 0, total_pages: 1, has_more: false}
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    status = normalize_status(Map.get(params, "status"))
    page = parse_page(Map.get(params, "page"))

    {:noreply, load_tasks(socket, status, page)}
  end

  @impl true
  def handle_event("update_comment", %{"entry_id" => entry_id, "comment" => comment}, socket) do
    {:noreply, assign(socket, comments: Map.put(socket.assigns.comments, entry_id, comment))}
  end

  def handle_event("approve", %{"id" => entry_id}, socket) do
    actor_id = socket.assigns[:current_user_id]
    comment = clean_comment(Map.get(socket.assigns.comments, entry_id))

    with %{} = entry <- Lexicon.get_entry(entry_id) || {:error, :not_found},
         {:ok, _} <- Lexicon.approve_entry(entry, actor_id: actor_id, comment: comment) do
      {:noreply,
       socket
       |> put_flash(:info, "ᠪᠠᠲᠤᠯᠠᠭᠳᠠᠯ᠎ᠠ")
       |> assign(comments: Map.delete(socket.assigns.comments, entry_id))
       |> load_tasks(socket.assigns.status, socket.assigns.page)}
    else
      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, format_review_error(reason))
         |> load_tasks(socket.assigns.status, socket.assigns.page)}
    end
  end

  def handle_event("reject", %{"id" => entry_id}, socket) do
    actor_id = socket.assigns[:current_user_id]
    comment = clean_comment(Map.get(socket.assigns.comments, entry_id))

    with %{} = entry <- Lexicon.get_entry(entry_id) || {:error, :not_found},
         {:ok, _} <- Lexicon.reject_entry(entry, actor_id: actor_id, comment: comment) do
      {:noreply,
       socket
       |> put_flash(:info, "ᠪᠤᠴᠠᠭᠠᠭᠳᠠᠯ᠎ᠠ")
       |> assign(comments: Map.delete(socket.assigns.comments, entry_id))
       |> load_tasks(socket.assigns.status, socket.assigns.page)}
    else
      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, format_review_error(reason))
         |> load_tasks(socket.assigns.status, socket.assigns.page)}
    end
  end

  def handle_event("page", %{"page" => page_str}, socket) do
    page = parse_page(page_str)

    {:noreply,
     push_patch(socket, to: ~p"/admin/reviews?status=#{socket.assigns.status}&page=#{page}")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:reviews} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠰᠢᠨᠵᠢᠯᠭᠡ</h1>
        <p class="mn-subtitle">
          <span class="mn-upright">{@meta.total}</span>
        </p>

        <nav class="mn-tabs">
          <.link
            :for={{label, code} <- MnLabels.review_status_options()}
            patch={~p"/admin/reviews?status=#{code}"}
            class={["mn-tab", @status == code && "mn-tab--active"]}
          >
            {label}
          </.link>
        </nav>
      </header>

      <div :if={@items == []} class="mn-empty">ᠰᠢᠨᠵᠢᠯᠡᠬᠦ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <article :for={item <- @items} class="mn-review-card">
        <% task = item.task %>
        <% entry = task.entry %>
        <% senses = Enum.sort_by(entry.definitions || [], & &1.sense_number) %>

        <div class="mn-card-head">{primary_lemma(entry) || "—"}</div>

        <div class="mn-card-meta">
          <.mn_status_badge status={task.status} kind={:review} />
          <span class="mn-upright">{entry.entry_code}</span>
        </div>

        <div :if={senses != []} class="mn-sense-list">
          <div :for={d <- senses} class="mn-sense-item">
            <div class="mn-card-meta">
              <span class="mn-upright">{d.sense_number}.</span>
              <span :if={d.part_of_speech} class="mn-badge">
                {MnLabels.pos_label(d.part_of_speech)}
              </span>
            </div>
            <div class="mn-card-body">{d.definition_text}</div>
          </div>
        </div>

        <div class="mn-card-meta">
          <%= for es <- entry.entry_sources || [], es.source do %>
            <span class={[
              "mn-badge",
              if(LexiconSource.publishable?(es.source),
                do: "mn-badge--published",
                else: "mn-badge--invalid"
              )
            ]}>
              {es.source.name}
            </span>
          <% end %>
        </div>

        <div
          :if={task.status == "pending"}
          class={["mn-quality-box", item.issues != [] && "mn-quality-box--warn"]}
        >
          <span :if={item.issues == []}>ᠨᠡᠶᠢᠲᠡᠯᠡᠬᠦ ᠳᠦ ᠪᠡᠯᠡᠨ</span>
          <ul :if={item.issues != []} class="mn-issue-list">
            <li :for={issue <- item.issues}>{MnLabels.quality_issue(issue)}</li>
          </ul>
        </div>

        <div :if={task.status != "pending" and task.review_comment} class="mn-card-body">
          {task.review_comment}
        </div>

        <form :if={task.status == "pending"} phx-change="update_comment" class="mn-field">
          <input type="hidden" name="entry_id" value={task.entry_id} />
          <label for={"review-comment-#{task.id}"}>ᠰᠢᠨᠵᠢᠯᠭᠡᠨ ᠦ ᠰᠠᠨᠠᠯ</label>
          <textarea
            id={"review-comment-#{task.id}"}
            name="comment"
            rows="2"
            phx-debounce="200"
            class="mn-textarea"
            data-mgl-ime
          >{Map.get(@comments, task.entry_id, "")}</textarea>
        </form>

        <div class="mn-admin-actions">
          <button
            :if={task.status == "pending"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve"
            phx-value-id={task.entry_id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            :if={task.status == "pending"}
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="reject"
            phx-value-id={task.entry_id}
          >
            ᠪᠤᠴᠠᠭᠠᠬᠤ
          </button>
          <.link
            :if={@can_manage}
            navigate={~p"/admin/entries/#{task.entry_id}"}
            class="mn-btn"
          >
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

  defp load_tasks(socket, status, page) do
    %{tasks: tasks, meta: meta} =
      Lexicon.list_review_tasks_paginated(status: status, page: page, per_page: @per_page)

    items =
      Enum.map(tasks, fn task ->
        issues =
          if task.status == "pending" do
            case Quality.check_entry_for_publish(task.entry) do
              :ok -> []
              {:error, list} -> list
            end
          else
            []
          end

        %{task: task, issues: issues}
      end)

    assign(socket, status: status, page: page, items: items, meta: meta)
  end

  defp normalize_status(status) when status in ["pending", "approved", "rejected"], do: status
  defp normalize_status(_), do: "pending"

  defp parse_page(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, _} when n > 0 -> n
      _ -> 1
    end
  end

  defp parse_page(val) when is_integer(val) and val > 0, do: val
  defp parse_page(_), do: 1

  defp clean_comment(nil), do: nil

  defp clean_comment(text) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp format_review_error(:not_found), do: "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  defp format_review_error(:invalid_status), do: "ᠰᠢᠨᠵᠢᠯᠡᠬᠦ ᠲᠥᠯᠥᠪ ᠲᠦ ᠪᠢᠰᠢ"

  defp format_review_error({:quality_failed, issues}) when is_list(issues) do
    Enum.map_join(issues, "᠂ ", &MnLabels.quality_issue/1)
  end

  defp format_review_error(_), do: "ᠰᠢᠨᠵᠢᠯᠭᠡ ᠠᠮᠵᠢᠯᠲᠠ ᠦᠭᠡᠢ"

  defp primary_lemma(entry) do
    case Lexicon.primary_lemma(entry) do
      nil -> nil
      lemma -> lemma.lemma_text
    end
  end
end
