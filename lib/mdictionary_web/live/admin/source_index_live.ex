defmodule MdictionaryWeb.Admin.SourceIndexLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Sources
  alias Mdictionary.Sources.LexiconSource
  alias MdictionaryWeb.MnLabels

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ",
       sources: Sources.list_sources(),
       editing: nil,
       form_seq: 1
     )
     |> reset_form(%LexiconSource{source_type: "dictionary", attribution_required: true})}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply,
     socket
     |> assign(editing: nil)
     |> bump_form_seq()
     |> reset_form(%LexiconSource{source_type: "dictionary", attribution_required: true})}
  end

  def handle_event("edit", %{"id" => id}, socket) do
    case Sources.get_source(id) do
      nil ->
        {:noreply, put_flash(socket, :error, "ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")}

      source ->
        {:noreply,
         socket
         |> assign(editing: source)
         |> bump_form_seq()
         |> reset_form(source)}
    end
  end

  def handle_event("save", %{"source" => params}, socket) do
    result =
      case socket.assigns.editing do
        nil -> Sources.create_source(params)
        %LexiconSource{} = source -> Sources.update_source(source, params)
      end

    case result do
      {:ok, _source} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠬᠠᠳᠠᠭᠠᠯᠠᠭᠳᠠᠯ᠎ᠠ")
         |> assign(sources: Sources.list_sources(), editing: nil)
         |> bump_form_seq()
         |> reset_form(%LexiconSource{source_type: "dictionary", attribution_required: true})}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         socket
         |> put_flash(:error, "ᠬᠠᠳᠠᠭᠠᠯᠠᠵᠤ ᠴᠢᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ")
         |> assign(form: to_form(changeset, as: :source))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:sources} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</h1>
        <div class="mn-admin-actions">
          <button type="button" class="mn-btn mn-btn-primary" phx-click="new">
            ᠰᠢᠨ᠎ᠡ ᠡᠬᠢ
          </button>
        </div>
      </header>

      <.form for={@form} id="source-form" phx-submit="save" class="mn-panel mn-panel--tint">
        <h2 class="mn-h2">
          {if @editing, do: "ᠡᠬᠢ ᠵᠠᠰᠠᠬᠤ", else: "ᠰᠢᠨ᠎ᠡ ᠡᠬᠢ"}
        </h2>

        <div class="mn-field">
          <label for="source-name">ᠨᠡᠷ᠎ᠡ</label>
          <input
            id="source-name"
            type="text"
            name={@form[:name].name}
            value={@form[:name].value}
            class="mn-input"
            data-mgl-ime
            required
          />
          <span :if={@form[:name].errors != []} class="mn-field-error">
            {MnLabels.source_field_error(:name)}
          </span>
        </div>

        <div class="mn-field">
          <label>ᠲᠥᠷᠥᠯ</label>
          <.mn_select
            id={"source-type-select-#{(@editing && @editing.id) || "new"}-#{@form_seq}"}
            name={@form[:source_type].name}
            value={@form[:source_type].value}
            options={MnLabels.source_type_options()}
            required
          />
        </div>

        <div class="mn-field">
          <label for="source-author">ᠵᠣᠬᠢᠶᠠᠭᠴᠢ</label>
          <input
            id="source-author"
            type="text"
            name={@form[:author].name}
            value={@form[:author].value}
            class="mn-input"
            data-mgl-ime
          />
        </div>

        <div class="mn-field">
          <label for="source-publisher">ᠬᠡᠪᠯᠡᠯ</label>
          <input
            id="source-publisher"
            type="text"
            name={@form[:publisher].name}
            value={@form[:publisher].value}
            class="mn-input"
            data-mgl-ime
          />
        </div>

        <div class="mn-field">
          <label for="source-year">ᠣᠨ</label>
          <input
            id="source-year"
            type="number"
            name={@form[:publication_year].name}
            value={@form[:publication_year].value}
            class="mn-input mn-input-latin"
          />
          <span :if={@form[:publication_year].errors != []} class="mn-field-error">
            {MnLabels.source_field_error(:publication_year)}
          </span>
        </div>

        <div class="mn-field">
          <label for="source-license">ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯ</label>
          <input
            id="source-license"
            type="text"
            name={@form[:license_code].name}
            value={@form[:license_code].value}
            placeholder="CC-BY-4.0"
            class="mn-input mn-input-latin"
            required
          />
          <span :if={@form[:license_code].errors != []} class="mn-field-error">
            {MnLabels.source_field_error(:license_code)}
          </span>
        </div>

        <div class="mn-field">
          <label for="source-license-url">ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯ ᠦᠨ ᠬᠣᠯᠪᠣᠭᠠᠰᠤ</label>
          <input
            id="source-license-url"
            type="url"
            name={@form[:license_url].name}
            value={@form[:license_url].value}
            class="mn-input mn-input-latin"
          />
          <span :if={@form[:license_url].errors != []} class="mn-field-error">
            {MnLabels.source_field_error(:license_url)}
          </span>
        </div>

        <div class="mn-field">
          <label class="mn-check">
            <input type="hidden" name={@form[:commercial_use_allowed].name} value="false" />
            <input
              type="checkbox"
              name={@form[:commercial_use_allowed].name}
              value="true"
              checked={checked?(@form[:commercial_use_allowed].value)}
            />
            <span>ᠬᠤᠳᠠᠯᠳᠤᠭᠠᠨ ᠳᠤ ᠬᠡᠷᠡᠭᠯᠡᠬᠦ</span>
          </label>

          <label class="mn-check">
            <input type="hidden" name={@form[:modification_allowed].name} value="false" />
            <input
              type="checkbox"
              name={@form[:modification_allowed].name}
              value="true"
              checked={checked?(@form[:modification_allowed].value)}
            />
            <span>ᠥᠭᠡᠷᠡᠴᠢᠯᠡᠵᠦ ᠪᠣᠯᠬᠤ</span>
          </label>

          <label class="mn-check">
            <input type="hidden" name={@form[:redistribution_allowed].name} value="false" />
            <input
              type="checkbox"
              name={@form[:redistribution_allowed].name}
              value="true"
              checked={checked?(@form[:redistribution_allowed].value)}
            />
            <span>ᠲᠦᠭᠡᠭᠡᠵᠦ ᠪᠣᠯᠬᠤ</span>
          </label>

          <label class="mn-check">
            <input type="hidden" name={@form[:attribution_required].name} value="false" />
            <input
              type="checkbox"
              name={@form[:attribution_required].name}
              value="true"
              checked={checked?(@form[:attribution_required].value)}
            />
            <span>ᠡᠬᠢ ᠳᠤᠷᠠᠳᠬᠤ</span>
          </label>
        </div>

        <div class="mn-admin-actions">
          <button type="submit" class="mn-btn mn-btn-primary">ᠬᠠᠳᠠᠭᠠᠯᠠᠬᠤ</button>
          <button :if={@editing} type="button" class="mn-btn mn-btn-subtle" phx-click="new">
            ᠪᠣᠯᠢᠬᠤ
          </button>
        </div>
      </.form>

      <div :if={@sources == []} class="mn-empty">ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <article :for={source <- @sources} class="mn-entry-card">
        <div class="mn-card-head">{source.name}</div>
        <div class="mn-card-meta">
          <span class="mn-badge">{MnLabels.source_type(source.source_type)}</span>
          <span class={[
            "mn-badge",
            if(LexiconSource.publishable?(source),
              do: "mn-badge--published",
              else: "mn-badge--invalid"
            )
          ]}>
            {if LexiconSource.publishable?(source),
              do: "ᠨᠡᠶᠢᠲᠡᠯᠡᠵᠦ ᠪᠣᠯᠤᠨ᠎ᠠ",
              else: "ᠵᠥᠪᠰᠢᠶᠡᠷᠡᠯ ᠲᠣᠳᠣᠷᠬᠠᠢ ᠪᠤᠰᠤ"}
          </span>
        </div>
        <div class="mn-card-meta">
          <span class="mn-upright">{source.license_code}</span>
          <span :if={source.publication_year} class="mn-upright">{source.publication_year}</span>
        </div>
        <div :if={source.author} class="mn-card-body">{source.author}</div>
        <div class="mn-admin-actions">
          <button type="button" class="mn-btn" phx-click="edit" phx-value-id={source.id}>
            ᠵᠠᠰᠠᠬᠤ
          </button>
        </div>
      </article>
    </.mn_shell>
    """
  end

  defp bump_form_seq(socket), do: assign(socket, form_seq: socket.assigns.form_seq + 1)

  defp reset_form(socket, source) do
    assign(socket, form: to_form(Sources.change_source(source), as: :source))
  end

  defp checked?(val), do: val in [true, "true"]
end
