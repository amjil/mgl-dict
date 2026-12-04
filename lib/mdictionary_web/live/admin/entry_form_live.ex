defmodule MdictionaryWeb.Admin.EntryFormLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.Entry
  alias Mdictionary.Quality
  alias Mdictionary.Sources
  alias MdictionaryWeb.Admin.EntryFormComponents, as: FormUI
  alias MdictionaryWeb.MnLabels

  @valid_tabs ~w(basic forms context relations revisions)

  @impl true
  def mount(params, _session, socket) do
    sources = Sources.list_sources()
    parts = Lexicon.list_parts_of_speech()
    tags = Lexicon.list_grammatical_tags()

    case params do
      %{"id" => id} ->
        case Lexicon.get_entry(id) do
          nil ->
            {:ok,
             socket
             |> put_flash(:error, "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
             |> push_navigate(to: ~p"/admin/entries")}

          entry ->
            {:ok,
             socket
             |> assign(
               page_title: "ᠦᠭᠡ ᠵᠠᠰᠠᠬᠤ",
               mode: :edit,
               tab: "basic",
               form_seq: 1,
               sources: sources,
               parts_of_speech: parts,
               grammatical_tags: tags,
               relation_query: "",
               relation_targets: Lexicon.search_relation_targets("", exclude_id: entry.id),
               relation_targets_ver: 1,
               revisions: []
             )
             |> refresh_entry(entry)}
        end

      _ ->
        {:ok,
         assign(socket,
           page_title: "ᠰᠢᠨ᠎ᠡ ᠦᠭᠡ",
           mode: :new,
           tab: "basic",
           form_seq: 1,
           entry: %Entry{lemmas: [], definitions: [], examples: [], etymologies: []},
           form: to_form(empty_form(), as: :entry),
           sources: sources,
           parts_of_speech: parts,
           grammatical_tags: tags,
           relations: [],
           relation_query: "",
           relation_targets: [],
           relation_targets_ver: 0,
           quality_issues: [],
           revisions: []
         )}
    end
  end

  @impl true
  def handle_params(params, _uri, %{assigns: %{mode: :edit, entry: %Entry{} = entry}} = socket) do
    tab = normalize_tab(Map.get(params, "tab"))
    revisions = if tab == "revisions", do: Lexicon.list_revisions(entry.id), else: []
    {:noreply, assign(socket, tab: tab, revisions: revisions)}
  end

  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  ## Entry & review events

  @impl true
  def handle_event("save", %{"entry" => params}, socket) do
    actor_id = actor_id(socket)

    result =
      case socket.assigns.mode do
        :new -> Lexicon.create_entry(params, actor_id: actor_id)
        :edit -> Lexicon.update_entry(socket.assigns.entry, params, actor_id: actor_id)
      end

    case result do
      {:ok, entry} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠬᠠᠳᠠᠭᠠᠯᠠᠭᠳᠠᠯ᠎ᠠ")
         |> push_navigate(to: ~p"/admin/entries/#{entry.id}")}

      {:error, :not_found} ->
        {:noreply,
         socket
         |> put_flash(:error, "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
         |> push_navigate(to: ~p"/admin/entries")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> put_flash(:error, "ᠬᠠᠳᠠᠭᠠᠯᠠᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
         |> assign(form: to_form(params, as: :entry, errors: changeset.errors))}
    end
  end

  def handle_event("submit_review", _params, socket) do
    case Lexicon.submit_for_review(socket.assigns.entry, actor_id: actor_id(socket)) do
      {:ok, entry} ->
        {:noreply, socket |> put_flash(:info, "ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠭᠳᠡᠯ᠎ᠡ") |> refresh_entry(entry)}

      {:error, :not_found} ->
        {:noreply,
         socket
         |> put_flash(:error, "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
         |> push_navigate(to: ~p"/admin/entries")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠵᠦ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  ## Senses

  def handle_event("add_definition", %{"definition" => params}, socket) do
    case Lexicon.add_definition(socket.assigns.entry.id, params, actor_id: actor_id(socket)) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠨᠡᠮᠡᠭᠳᠡᠯ᠎ᠡ")
         |> bump_form_seq()
         |> reload_entry()}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, definition_error(reason))}
    end
  end

  def handle_event("update_definition", %{"definition" => %{"id" => id} = params}, socket) do
    case Lexicon.update_definition(id, Map.delete(params, "id"),
           actor_id: actor_id(socket),
           entry_id: socket.assigns.entry.id
         ) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "ᠬᠠᠳᠠᠭᠠᠯᠠᠭᠳᠠᠯ᠎ᠠ") |> reload_entry()}
      {:error, reason} -> {:noreply, put_flash(socket, :error, definition_error(reason))}
    end
  end

  def handle_event("delete_definition", %{"id" => id}, socket) do
    case Lexicon.delete_definition(id,
           actor_id: actor_id(socket),
           entry_id: socket.assigns.entry.id
         ) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "ᠤᠰᠠᠳᠬᠠᠭᠳᠠᠯ᠎ᠠ") |> reload_entry()}
      {:error, reason} -> {:noreply, put_flash(socket, :error, definition_error(reason))}
    end
  end

  ## Lemma children (written forms, morphology, pronunciations)

  def handle_event("add_written_form", %{"written_form" => params}, socket) do
    add_lemma_child(socket, &Lexicon.add_written_form/2, params)
  end

  def handle_event("approve_written_form", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_written_form/2, id)
  end

  def handle_event("delete_written_form", %{"id" => id}, socket) do
    delete_child(socket, &Lexicon.delete_written_form/2, id)
  end

  def handle_event("add_morph", %{"morph" => params}, socket) do
    add_lemma_child(socket, &Lexicon.add_morphological_form/2, params)
  end

  def handle_event("approve_morph", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_morphological_form/2, id)
  end

  def handle_event("delete_morph", %{"id" => id}, socket) do
    delete_child(socket, &Lexicon.delete_morphological_form/2, id)
  end

  def handle_event("add_pronunciation", %{"pronunciation" => params}, socket) do
    add_lemma_child(socket, &Lexicon.add_pronunciation/2, params)
  end

  def handle_event("approve_pronunciation", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_pronunciation/2, id)
  end

  def handle_event("delete_pronunciation", %{"id" => id}, socket) do
    delete_child(socket, &Lexicon.delete_pronunciation/2, id)
  end

  ## Entry children (examples, etymologies, relations)

  def handle_event("add_example", %{"example" => params}, socket) do
    add_entry_child(socket, &Lexicon.add_example/2, params)
  end

  def handle_event("approve_example", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_example/2, id)
  end

  def handle_event("delete_example", %{"id" => id}, socket) do
    delete_child(socket, &Lexicon.delete_example/2, id)
  end

  def handle_event("add_etymology", %{"etymology" => params}, socket) do
    add_entry_child(socket, &Lexicon.add_etymology/2, params)
  end

  def handle_event("approve_etymology", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_etymology/2, id)
  end

  def handle_event("delete_etymology", %{"id" => id}, socket) do
    delete_child(socket, &Lexicon.delete_etymology/2, id)
  end

  def handle_event("search_relation_targets", %{"target_search" => %{"q" => q}}, socket) do
    targets = Lexicon.search_relation_targets(q, exclude_id: socket.assigns.entry.id)

    {:noreply,
     assign(socket,
       relation_query: q,
       relation_targets: targets,
       relation_targets_ver: socket.assigns.relation_targets_ver + 1
     )}
  end

  def handle_event("add_relation", %{"relation" => params}, socket) do
    add_entry_child(socket, &Lexicon.add_relation/2, params)
  end

  def handle_event("approve_relation", %{"id" => id}, socket) do
    approve_child(socket, &Lexicon.approve_relation/2, id)
  end

  def handle_event("delete_relation", %{"id" => id}, socket) do
    case Lexicon.delete_relation(id, entry_id: socket.assigns.entry.id) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠤᠰᠠᠳᠬᠠᠭᠳᠠᠯ᠎ᠠ")
         |> assign(relations: Lexicon.relations_for(socket.assigns.entry.id))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(
        :sorted_definitions,
        Enum.sort_by(assigns.entry.definitions || [], & &1.sense_number)
      )
      |> assign(:lemma, Lexicon.primary_lemma(assigns.entry))
      |> assign(:pos_options, pos_options(assigns.parts_of_speech))
      |> assign(:source_options, source_options(assigns.sources))
      |> assign(:tag_options, tag_options(assigns.grammatical_tags))

    ~H"""
    <.mn_shell active={:entries} current_scopes={@current_scopes} flash={@flash}>
      <FormUI.entry_header mode={@mode} tab={@tab} entry={@entry} lemma={@lemma} />

      <FormUI.basic_tab
        :if={@mode == :new or @tab == "basic"}
        mode={@mode}
        form={@form}
        form_seq={@form_seq}
        quality_issues={@quality_issues}
        sorted_definitions={@sorted_definitions}
        pos_options={@pos_options}
        source_options={@source_options}
      />

      <FormUI.forms_tab
        :if={@mode == :edit and @tab == "forms"}
        lemma={@lemma}
        form_seq={@form_seq}
        tag_options={@tag_options}
      />

      <FormUI.context_tab
        :if={@mode == :edit and @tab == "context"}
        entry={@entry}
        sorted_definitions={@sorted_definitions}
        form_seq={@form_seq}
      />

      <FormUI.relations_tab
        :if={@mode == :edit and @tab == "relations"}
        entry={@entry}
        relations={@relations}
        relation_query={@relation_query}
        relation_targets={@relation_targets}
        relation_targets_ver={@relation_targets_ver}
        form_seq={@form_seq}
      />

      <FormUI.revisions_tab :if={@mode == :edit and @tab == "revisions"} revisions={@revisions} />
    </.mn_shell>
    """
  end

  ## Private helpers

  defp add_lemma_child(socket, add_fun, params) do
    with %{id: lemma_id} <- Lexicon.primary_lemma(socket.assigns.entry),
         {:ok, _} <- add_fun.(lemma_id, params) do
      {:noreply, socket |> put_flash(:info, "ᠨᠡᠮᠡᠭᠳᠡᠯ᠎ᠡ") |> bump_form_seq() |> reload_entry()}
    else
      nil -> {:noreply, put_flash(socket, :error, "ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ")}
      {:error, _} -> {:noreply, put_flash(socket, :error, "ᠨᠡᠮᠡᠵᠦ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  defp add_entry_child(socket, add_fun, params) do
    case add_fun.(socket.assigns.entry.id, params) do
      {:ok, _} ->
        {:noreply, socket |> put_flash(:info, "ᠨᠡᠮᠡᠭᠳᠡᠯ᠎ᠡ") |> bump_form_seq() |> reload_entry()}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "ᠨᠡᠮᠡᠵᠦ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  defp approve_child(socket, approve_fun, id) do
    case approve_fun.(id, entry_id: socket.assigns.entry.id, actor_id: actor_id(socket)) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "ᠪᠠᠲᠤᠯᠠᠭᠳᠠᠯ᠎ᠠ") |> reload_entry()}
      {:error, _} -> {:noreply, put_flash(socket, :error, "ᠪᠠᠲᠤᠯᠠᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  defp delete_child(socket, delete_fun, id) do
    case delete_fun.(id, entry_id: socket.assigns.entry.id) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "ᠤᠰᠠᠳᠬᠠᠭᠳᠠᠯ᠎ᠠ") |> reload_entry()}
      {:error, _} -> {:noreply, put_flash(socket, :error, "ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}
    end
  end

  defp normalize_tab(tab) when tab in @valid_tabs, do: tab
  defp normalize_tab(_), do: "basic"

  defp actor_id(socket), do: socket.assigns[:current_user_id]
  defp bump_form_seq(socket), do: assign(socket, form_seq: socket.assigns.form_seq + 1)

  defp definition_error(:in_use), do: "ᠡᠨᠡ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠵᠢᠰᠢᠶ᠎ᠡ ᠳᠦ ᠬᠡᠷᠡᠭᠯᠡᠭᠳᠡᠵᠦ ᠪᠤᠢ"
  defp definition_error(:last_definition), do: "ᠢᠳᠡᠪᠬᠢᠲᠡᠢ ᠨᠢᠭᠡ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠦᠯᠡᠳᠡᠬᠦ ᠶᠣᠰᠣᠲᠠᠢ"
  defp definition_error(:not_found), do: "ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"
  defp definition_error(_), do: "ᠬᠠᠳᠠᠭᠠᠯᠠᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ"

  defp reload_entry(socket) do
    case Lexicon.get_entry(socket.assigns.entry.id) do
      nil ->
        socket
        |> put_flash(:error, "ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
        |> push_navigate(to: ~p"/admin/entries")

      entry ->
        socket
        |> refresh_entry(entry)
        |> maybe_refresh_revisions(entry)
    end
  end

  defp refresh_entry(socket, entry) do
    issues =
      case Quality.check_entry_for_publish(entry) do
        :ok -> []
        {:error, list} -> list
      end

    assign(socket,
      entry: entry,
      form: to_form(entry_to_form(entry), as: :entry),
      relations: Lexicon.relations_for(entry.id),
      quality_issues: issues
    )
  end

  defp maybe_refresh_revisions(%{assigns: %{tab: "revisions"}} = socket, entry) do
    assign(socket, revisions: Lexicon.list_revisions(entry.id))
  end

  defp maybe_refresh_revisions(socket, _entry), do: socket

  defp pos_options(parts) do
    [{"—", ""} | Enum.map(parts, fn p -> {MnLabels.pos_label(p), p.code} end)]
  end

  defp source_options(sources) do
    [{"—", ""} | Enum.map(sources, fn s -> {s.name, s.id} end)]
  end

  defp tag_options(tags) do
    [{"—", ""} | Enum.map(tags, fn t -> {MnLabels.tag_label(t), t.id} end)]
  end

  defp empty_form do
    %{
      "entry_code" => "",
      "lemma_text" => "",
      "definition_text" => "",
      "part_of_speech" => "",
      "source_id" => ""
    }
  end

  defp entry_to_form(entry) do
    primary = Lexicon.primary_lemma(entry)
    definition = Enum.min_by(entry.definitions || [], & &1.sense_number, fn -> nil end)
    source = List.first(entry.entry_sources || [])

    %{
      "entry_code" => entry.entry_code,
      "lemma_text" => (primary && primary.lemma_text) || "",
      "definition_text" => (definition && definition.definition_text) || "",
      "part_of_speech" =>
        (definition && definition.part_of_speech && definition.part_of_speech.code) || "",
      "source_id" => (definition && definition.source_id) || (source && source.source_id) || ""
    }
  end
end
