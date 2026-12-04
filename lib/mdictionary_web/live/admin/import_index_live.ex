defmodule MdictionaryWeb.Admin.ImportIndexLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Imports
  alias Mdictionary.Sources
  alias MdictionaryWeb.MnLabels

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Mdictionary.PubSub, Imports.batches_topic())
    end

    {:ok,
     socket
     |> assign(
       page_title: "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ",
       show_paste: false,
       batches: Imports.list_batches(),
       sources: Sources.list_sources(),
       upload_form:
         to_form(
           %{"name" => "", "format" => "jsonl", "source_id" => ""},
           as: :upload
         ),
       paste_form:
         to_form(
           %{"name" => "", "format" => "jsonl", "source_id" => ""},
           as: :import
         )
     )
     |> allow_upload(:import_file,
       accept: ~w(.csv .json .jsonl),
       max_entries: 1,
       max_file_size: 5_000_000
     )}
  end

  @impl true
  def handle_info({:import_batch_updated, _batch}, socket) do
    {:noreply, assign(socket, batches: Imports.list_batches())}
  end

  @impl true
  def handle_event("validate_upload", %{"upload" => params}, socket) do
    {:noreply, assign(socket, upload_form: to_form(params, as: :upload))}
  end

  def handle_event("toggle_paste", _params, socket) do
    {:noreply, assign(socket, show_paste: not socket.assigns.show_paste)}
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :import_file, ref)}
  end

  def handle_event("create_upload", %{"upload" => params}, socket) do
    source_id = params["source_id"]

    # Validate the source BEFORE consuming the upload, so a missing source never destroys the file.
    cond do
      source_id in [nil, ""] ->
        {:noreply,
         socket
         |> put_flash(:error, MnLabels.import_error(:missing_source))
         |> assign(upload_form: to_form(params, as: :upload))}

      not Sources.publishable_source?(source_id) ->
        {:noreply,
         socket
         |> put_flash(:error, MnLabels.import_error(:missing_or_invalid_source))
         |> assign(upload_form: to_form(params, as: :upload))}

      true ->
        do_consume_upload(socket, params, source_id)
    end
  end

  # Paste form intentionally omits phx-change so large text is never streamed per keystroke.
  def handle_event("create", %{"import" => params}, socket) do
    source_id = params["source_id"]
    format = params["format"] || "jsonl"
    content = params["content"] || ""
    name = params["name"]
    actor_id = socket.assigns[:current_user_id]

    case Imports.create_batch_from_content(content, format, source_id,
           name: name,
           actor_id: actor_id,
           auto_process: :async
         ) do
      {:ok, batch} ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠳᠠᠷᠠᠭᠠᠯᠠᠯ ᠳᠤ ᠣᠷᠣᠯ᠎ᠠ")
         |> push_navigate(to: ~p"/admin/imports/#{batch.id}")}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, MnLabels.import_error(reason))
         |> assign(paste_form: to_form(Map.drop(params, ["content"]), as: :import))}
    end
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :source_options, source_options(assigns.sources))

    ~H"""
    <.mn_shell active={:imports} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ</h1>
        <p class="mn-subtitle">
          <span class="mn-upright">CSV · JSON · JSONL</span>
        </p>
      </header>

      <.form
        for={@upload_form}
        id="import-upload-form"
        phx-change="validate_upload"
        phx-submit="create_upload"
        class="mn-panel mn-panel--tint"
      >
        <h2 class="mn-h2">ᠹᠠᠶᠢᠯ ᠠᠴᠢᠶᠠᠯᠠᠬᠤ</h2>

        <div class="mn-field">
          <label for="upload-name">ᠨᠡᠷ᠎ᠡ</label>
          <input
            id="upload-name"
            type="text"
            name={@upload_form[:name].name}
            value={@upload_form[:name].value}
            class="mn-input"
            data-mgl-ime
          />
        </div>

        <div class="mn-field">
          <label>ᠬᠡᠯᠪᠡᠷᠢ</label>
          <.mn_select
            id="upload-format-select"
            name={@upload_form[:format].name}
            value={@upload_form[:format].value}
            options={MnLabels.import_format_options()}
          />
        </div>

        <div class="mn-field">
          <label>ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</label>
          <.mn_select
            id="upload-source-select"
            name={@upload_form[:source_id].name}
            value={@upload_form[:source_id].value}
            options={@source_options}
            required
          />
        </div>

        <div class="mn-field" phx-drop-target={@uploads.import_file.ref}>
          <label>ᠹᠠᠶᠢᠯ (<span class="mn-upright">5MB</span>)</label>
          <div class="mn-file-picker">
            <.live_file_input upload={@uploads.import_file} class="mn-file-input-hidden" />
            <label for={@uploads.import_file.ref} class="mn-btn">
              ᠹᠠᠶᠢᠯ ᠰᠣᠩᠭᠣᠬᠤ
            </label>
          </div>

          <div :for={entry <- @uploads.import_file.entries} class="mn-card-meta">
            <span class="mn-upright">{entry.client_name} ({entry.progress}%)</span>
            <button
              type="button"
              phx-click="cancel_upload"
              phx-value-ref={entry.ref}
              class="mn-btn mn-btn-subtle"
            >
              ᠪᠣᠯᠢᠬᠤ
            </button>
            <span :for={err <- upload_errors(@uploads.import_file, entry)} class="mn-field-error">
              {MnLabels.upload_error(err)}
            </span>
          </div>

          <span :for={err <- upload_errors(@uploads.import_file)} class="mn-field-error">
            {MnLabels.upload_error(err)}
          </span>
        </div>

        <button type="submit" class="mn-btn mn-btn-primary">ᠠᠴᠢᠶᠠᠯᠠᠵᠤ ᠰᠢᠯᠭᠠᠬᠤ</button>
      </.form>

      <section class="mn-panel mn-panel--soft">
        <div class="mn-admin-actions">
          <h2 class="mn-h2">ᠪᠢᠴᠢᠪᠦᠷᠢ ᠨᠠᠭᠠᠬᠤ</h2>
          <button type="button" class="mn-btn mn-btn-subtle" phx-click="toggle_paste">
            {if @show_paste, do: "ᠬᠠᠭᠠᠬᠤ", else: "ᠨᠡᠭᠡᠭᠡᠬᠦ"}
          </button>
        </div>

        <.form
          :if={@show_paste}
          for={@paste_form}
          id="import-form"
          phx-submit="create"
          class="mn-form-col"
        >
          <div class="mn-field">
            <label for="paste-name">ᠨᠡᠷ᠎ᠡ</label>
            <input
              id="paste-name"
              type="text"
              name={@paste_form[:name].name}
              value={@paste_form[:name].value}
              class="mn-input"
              data-mgl-ime
            />
          </div>

          <div class="mn-field">
            <label>ᠬᠡᠯᠪᠡᠷᠢ</label>
            <.mn_select
              id="paste-format-select"
              name={@paste_form[:format].name}
              value={@paste_form[:format].value}
              options={MnLabels.import_format_options()}
            />
          </div>

          <div class="mn-field">
            <label>ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</label>
            <.mn_select
              id="paste-source-select"
              name={@paste_form[:source_id].name}
              value={@paste_form[:source_id].value}
              options={@source_options}
              required
            />
          </div>

          <div class="mn-field">
            <label for="paste-content">ᠠᠭᠤᠯᠭ᠎ᠠ</label>
            <textarea
              id="paste-content"
              name="import[content]"
              class="mn-textarea mn-input-latin"
              rows="8"
              required
            ></textarea>
          </div>

          <button type="submit" class="mn-btn mn-btn-primary">ᠰᠢᠯᠭᠠᠬᠤ</button>
        </.form>
      </section>

      <section class="mn-panel">
        <h2 class="mn-h2">ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠶᠢᠨ ᠵᠢᠭᠰᠠᠭᠠᠯᠲᠠ</h2>

        <div :if={@batches == []} class="mn-empty">ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

        <article :for={batch <- @batches} class="mn-entry-card">
          <div class="mn-card-head">{batch.name}</div>
          <div class="mn-card-meta">
            <.mn_status_badge status={batch.status} kind={:import} />
            <span class="mn-badge mn-upright">{String.upcase(batch.format)}</span>
          </div>
          <div class="mn-card-meta">
            <span>ᠵᠥᠪ</span>
            <span class="mn-upright">{batch.stats["valid"] || 0}</span>
            <span>· ᠪᠤᠷᠤᠭᠤ</span>
            <span class="mn-upright">{batch.stats["invalid"] || 0}</span>
            <span>· ᠣᠷᠤᠭᠰᠠᠨ</span>
            <span class="mn-upright">{batch.stats["imported"] || 0}</span>
          </div>
          <.link navigate={~p"/admin/imports/#{batch.id}"} class="mn-btn">ᠨᠡᠭᠡᠭᠡᠬᠦ</.link>
        </article>
      </section>
    </.mn_shell>
    """
  end

  defp do_consume_upload(socket, params, source_id) do
    name = params["name"]
    selected_format = params["format"] || "jsonl"
    actor_id = socket.assigns[:current_user_id]

    results =
      consume_uploaded_entries(socket, :import_file, fn %{path: path}, entry ->
        format = infer_format(entry.client_name, selected_format)
        batch_name = if name in [nil, ""], do: entry.client_name, else: name

        {:ok,
         Imports.create_batch_from_file(path, format, source_id,
           name: batch_name,
           actor_id: actor_id,
           auto_process: :async
         )}
      end)

    case results do
      [] ->
        {:noreply, put_flash(socket, :error, "ᠹᠠᠶᠢᠯ ᠰᠣᠩᠭᠣᠨ᠎ᠠ ᠤᠤ")}

      [{:ok, batch}] ->
        {:noreply,
         socket
         |> put_flash(:info, "ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ ᠳᠠᠷᠠᠭᠠᠯᠠᠯ ᠳᠤ ᠣᠷᠣᠯ᠎ᠠ")
         |> push_navigate(to: ~p"/admin/imports/#{batch.id}")}

      [{:error, reason}] ->
        {:noreply,
         socket
         |> put_flash(:error, MnLabels.import_error(reason))
         |> assign(upload_form: to_form(params, as: :upload))}
    end
  end

  defp source_options(sources) do
    [{"—", ""} | Enum.map(sources, fn s -> {"#{s.name} (#{s.license_code})", s.id} end)]
  end

  defp infer_format(filename, fallback) when is_binary(filename) do
    case filename |> Path.extname() |> String.downcase() do
      ".csv" -> "csv"
      ".json" -> "json"
      ".jsonl" -> "jsonl"
      _ -> fallback
    end
  end

  defp infer_format(_, fallback), do: fallback
end
