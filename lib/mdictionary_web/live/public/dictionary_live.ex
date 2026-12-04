defmodule MdictionaryWeb.Public.DictionaryLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Lexicon
  alias Mdictionary.Search
  alias MdictionaryWeb.Public.DictionaryComponents, as: PubUI

  @valid_matches ~w(auto exact prefix)
  @search_limit 30

  @impl true
  def mount(_params, session, socket) do
    scopes = session |> Map.get("current_scopes") |> AuthAdapter.normalize_scopes()
    can_admin = AuthAdapter.authorize_scopes(scopes, "dictionary:review") == :ok

    {:ok,
     assign(socket,
       page_title: "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ",
       can_admin: can_admin,
       q: "",
       match: "auto",
       results: [],
       has_more: false,
       morph_candidates: [],
       published_count: Lexicon.count_entries(status: "published"),
       featured_entries: nil,
       selected_entry: nil,
       selected_relations: [],
       not_found?: false
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.trim()
    match = normalize_match(Map.get(params, "match"))

    socket =
      socket
      |> maybe_run_search(q, match)
      |> maybe_load_featured(q)
      |> load_selected_entry(socket.assigns.live_action, params)

    {:noreply, socket}
  end

  @impl true
  def handle_event("search", %{"search" => params}, socket) do
    q = params |> Map.get("q", "") |> to_string() |> String.trim()
    match = normalize_match(Map.get(params, "match", socket.assigns.match))

    {:noreply, push_patch(socket, to: search_path(q, match))}
  end

  def handle_event("set_match", %{"match" => match_param}, socket) do
    match = normalize_match(match_param)
    q = socket.assigns.q

    target =
      case socket.assigns.selected_entry do
        %{id: id} -> entry_path(id, q, match)
        nil -> search_path(q, match)
      end

    {:noreply, push_patch(socket, to: target)}
  end

  def handle_event("clear_search", _params, socket) do
    {:noreply,
     socket
     |> push_event("clear_search_input", %{})
     |> push_patch(to: ~p"/")}
  end

  def handle_event("random_entry", _params, socket) do
    exclude_id = socket.assigns.selected_entry && socket.assigns.selected_entry.id

    case Lexicon.random_published_entry_id(exclude_id: exclude_id) ||
           Lexicon.random_published_entry_id() do
      nil ->
        {:noreply, put_flash(socket, :info, "ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ")}

      id ->
        {:noreply, push_patch(socket, to: entry_path(id, socket.assigns.q, socket.assigns.match))}
    end
  end

  @impl true
  def render(assigns) do
    has_entry = not is_nil(assigns.selected_entry) or assigns.not_found?
    back_path = search_path(assigns.q, assigns.match)
    selected_id = assigns.selected_entry && assigns.selected_entry.id

    assigns =
      assigns
      |> assign(:has_entry, has_entry)
      |> assign(:back_path, back_path)
      |> assign(:selected_id, selected_id)
      |> assign(:has_query, assigns.q != "")

    ~H"""
    <PubUI.public_shell
      has_entry={@has_entry}
      can_admin={@can_admin}
      back_path={@back_path}
      flash={@flash}
    >
      <PubUI.search_column
        q={@q}
        match={@match}
        published_count={@published_count}
        has_query={@has_query}
        result_count={length(@results)}
      />

      <PubUI.entry_sheet
        :if={@selected_entry}
        entry={@selected_entry}
        relations={@selected_relations}
        q={@q}
        match={@match}
        back_path={@back_path}
      />

      <PubUI.entry_not_found :if={@not_found?} back_path={@back_path} />

      <PubUI.results_column
        :if={@has_query}
        results={@results}
        morph_candidates={@morph_candidates}
        selected_id={@selected_id}
        q={@q}
        match={@match}
        has_more={@has_more}
      />

      <PubUI.discover_column :if={not @has_query} entries={@featured_entries} />
    </PubUI.public_shell>
    """
  end

  defp maybe_load_featured(socket, "") do
    if is_nil(socket.assigns.featured_entries) do
      assign(socket, :featured_entries, Lexicon.list_featured_published_entries(limit: 12))
    else
      socket
    end
  end

  defp maybe_load_featured(socket, _q), do: socket

  defp maybe_run_search(socket, "", match) do
    assign(socket,
      q: "",
      match: match,
      results: [],
      has_more: false,
      morph_candidates: []
    )
  end

  defp maybe_run_search(socket, q, match) do
    if q == socket.assigns.q and match == socket.assigns.match and socket.assigns.results != [] do
      socket
    else
      {results, has_more} =
        case Search.search(q, match: match, limit: @search_limit) do
          {:ok, %{data: data, meta: %{has_more: more}}} -> {data, more}
          {:error, _} -> {[], false}
        end

      morph_candidates =
        if match == "auto" do
          case Search.morphology_lookup(q) do
            {:ok, %{data: list}} -> Enum.take(list, 6)
            {:error, _} -> []
          end
        else
          []
        end

      assign(socket,
        q: q,
        match: match,
        results: results,
        has_more: has_more,
        morph_candidates: morph_candidates
      )
    end
  end

  defp load_selected_entry(socket, :show, %{"id" => id}) do
    case Lexicon.get_published_entry(id) do
      nil ->
        assign(socket,
          selected_entry: nil,
          selected_relations: [],
          not_found?: true,
          page_title: "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
        )

      entry ->
        lemma = Lexicon.primary_lemma(entry)
        relations = Lexicon.public_relations_for(entry.id)

        assign(socket,
          selected_entry: entry,
          selected_relations: relations,
          not_found?: false,
          page_title: (lemma && lemma.lemma_text) || "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ"
        )
    end
  end

  defp load_selected_entry(socket, _action, _params) do
    assign(socket,
      selected_entry: nil,
      selected_relations: [],
      not_found?: false,
      page_title: "ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ"
    )
  end

  defp normalize_match(match) when match in @valid_matches, do: match
  defp normalize_match(_), do: "auto"

  defp search_path("", match) when match in ["", "auto"], do: ~p"/"
  defp search_path("", match), do: ~p"/?#{%{"match" => match}}"

  defp search_path(q, match) do
    params =
      %{"q" => q}
      |> then(&if(match not in ["", "auto"], do: Map.put(&1, "match", match), else: &1))

    ~p"/?#{params}"
  end

  defp entry_path(id, q, match) do
    params =
      %{}
      |> then(&if(q != "", do: Map.put(&1, "q", q), else: &1))
      |> then(&if(match not in ["", "auto"], do: Map.put(&1, "match", match), else: &1))

    if map_size(params) == 0 do
      ~p"/entries/#{id}"
    else
      ~p"/entries/#{id}?#{params}"
    end
  end
end
