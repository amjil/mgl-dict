defmodule MdictionaryWeb.Admin.EntryFormComponents do
  @moduledoc """
  Stateless vertical-lr function components for the 5 tabs of `EntryFormLive`.
  """
  use Phoenix.Component
  use MdictionaryWeb, :verified_routes

  import MdictionaryWeb.MnComponents, only: [mn_select: 1, mn_status_badge: 1]

  alias MdictionaryWeb.MnLabels

  attr :mode, :atom, required: true
  attr :tab, :string, required: true
  attr :entry, :map, required: true
  attr :lemma, :map, default: nil

  def entry_header(assigns) do
    ~H"""
    <header class="mn-header-col">
      <h1 class="mn-h1">
        {if @mode == :new, do: "ᠰᠢᠨ᠎ᠡ ᠦᠭᠡ", else: (@lemma && @lemma.lemma_text) || "ᠦᠭᠡ ᠵᠠᠰᠠᠬᠤ"}
      </h1>

      <div :if={@mode == :edit} class="mn-card-meta">
        <.mn_status_badge status={@entry.status} kind={:entry} />
        <span class="mn-upright">{@entry.entry_code}</span>
      </div>

      <nav :if={@mode == :edit} class="mn-tabs">
        <.link
          patch={~p"/admin/entries/#{@entry.id}?tab=basic"}
          class={["mn-tab", @tab == "basic" && "mn-tab--active"]}
        >
          ᠦᠨᠳᠦᠰᠦᠨ ᠪᠠ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ
        </.link>
        <.link
          patch={~p"/admin/entries/#{@entry.id}?tab=forms"}
          class={["mn-tab", @tab == "forms" && "mn-tab--active"]}
        >
          ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠ ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ
        </.link>
        <.link
          patch={~p"/admin/entries/#{@entry.id}?tab=context"}
          class={["mn-tab", @tab == "context" && "mn-tab--active"]}
        >
          ᠵᠢᠰᠢᠶ᠎ᠡ ᠪᠠ ᠢᠵᠠᠭᠤᠷ
        </.link>
        <.link
          patch={~p"/admin/entries/#{@entry.id}?tab=relations"}
          class={["mn-tab", @tab == "relations" && "mn-tab--active"]}
        >
          ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ
        </.link>
        <.link
          patch={~p"/admin/entries/#{@entry.id}?tab=revisions"}
          class={["mn-tab", @tab == "revisions" && "mn-tab--active"]}
        >
          ᠵᠠᠰᠠᠪᠤᠷᠢ ᠶᠢᠨ ᠲᠡᠦᠬᠡ
        </.link>
      </nav>

      <div class="mn-admin-actions">
        <button
          :if={@mode == :edit and @entry.status in ["draft", "rejected"]}
          type="button"
          phx-click="submit_review"
          class="mn-btn mn-btn-purple"
        >
          ᠰᠢᠨᠵᠢᠯᠭᠡ ᠳᠦ ᠢᠯᠡᠭᠡᠬᠦ
        </button>
        <.link navigate={~p"/admin/entries"} class="mn-btn">ᠪᠤᠴᠠᠬᠤ</.link>
      </div>
    </header>
    """
  end

  attr :mode, :atom, required: true
  attr :form, :any, required: true
  attr :form_seq, :integer, required: true
  attr :quality_issues, :list, required: true
  attr :sorted_definitions, :list, required: true
  attr :pos_options, :list, required: true
  attr :source_options, :list, required: true

  def basic_tab(assigns) do
    ~H"""
    <section
      :if={@mode == :edit}
      class={["mn-quality-box", @quality_issues != [] && "mn-quality-box--warn"]}
    >
      <h2 class="mn-h2">ᠴᠢᠨᠠᠷ ᠤᠨ ᠰᠢᠯᠭᠠᠯᠲᠠ</h2>
      <p :if={@quality_issues == []} class="mn-p">ᠨᠡᠶᠢᠲᠡᠯᠡᠬᠦ ᠳᠦ ᠪᠡᠯᠡᠨ</p>
      <ul :if={@quality_issues != []} class="mn-issue-list">
        <li :for={issue <- @quality_issues}>{MnLabels.quality_issue(issue)}</li>
      </ul>
    </section>

    <.form
      for={@form}
      id="entry-form"
      phx-submit="save"
      class="mn-panel mn-panel--soft"
    >
      <h2 class="mn-h2">ᠦᠨᠳᠦᠰᠦᠨ ᠮᠡᠳᠡᠭᠡᠯᠡᠯ</h2>

      <div class="mn-field">
        <label for="entry-code-input">ᠺᠣᠳ</label>
        <input
          id="entry-code-input"
          type="text"
          name={@form[:entry_code].name}
          value={@form[:entry_code].value}
          class="mn-input mn-input-latin"
          required
        />
        <span :if={@form[:entry_code].errors != []} class="mn-field-error">
          ᠺᠣᠳ ᠪᠤᠷᠤᠭᠤ ᠪᠤᠶᠤ ᠳᠠᠪᠬᠤᠴᠠᠭᠰᠠᠨ
        </span>
      </div>

      <div class="mn-field">
        <label for="entry-lemma-input">ᠲᠣᠯᠤᠭᠠᠢ ᠦᠭᠡ</label>
        <input
          id="entry-lemma-input"
          type="text"
          name={@form[:lemma_text].name}
          value={@form[:lemma_text].value}
          class="mn-input"
          data-mgl-ime
          required
        />
      </div>

      <div class="mn-field">
        <label for="entry-def-input">ᠲᠠᠶᠢᠯᠪᠤᠷᠢ</label>
        <textarea
          id="entry-def-input"
          name={@form[:definition_text].name}
          class="mn-textarea"
          rows="4"
          data-mgl-ime
        >{@form[:definition_text].value}</textarea>
      </div>

      <div class="mn-field">
        <label>ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ</label>
        <.mn_select
          id="pos-select"
          name={@form[:part_of_speech].name}
          value={@form[:part_of_speech].value}
          options={@pos_options}
        />
      </div>

      <div class="mn-field">
        <label>ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</label>
        <.mn_select
          id="source-select"
          name={@form[:source_id].name}
          value={@form[:source_id].value}
          options={@source_options}
        />
      </div>

      <div class="mn-admin-actions">
        <button type="submit" class="mn-btn mn-btn-primary">ᠬᠠᠳᠠᠭᠠᠯᠠᠬᠤ</button>
      </div>
    </.form>

    <%= if @mode == :edit do %>
      <form
        :for={d <- @sorted_definitions}
        id={"definition-#{d.id}"}
        phx-submit="update_definition"
        class="mn-panel"
      >
        <input type="hidden" name="definition[id]" value={d.id} />
        <div class="mn-card-meta">
          <span class="mn-badge">ᠤᠳᠬ᠎ᠠ <span class="mn-upright">{d.sense_number}</span></span>
          <.mn_status_badge status={d.status} kind={:entry} />
        </div>

        <div class="mn-field">
          <label>ᠲᠠᠶᠢᠯᠪᠤᠷᠢ</label>
          <textarea
            name="definition[definition_text]"
            class="mn-textarea"
            rows="3"
            data-mgl-ime
            required
          >{d.definition_text}</textarea>
        </div>

        <div class="mn-field">
          <label>ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ</label>
          <.mn_select
            id={"def-pos-#{d.id}"}
            name="definition[part_of_speech]"
            value={d.part_of_speech && d.part_of_speech.code}
            options={@pos_options}
          />
        </div>

        <div class="mn-field">
          <label>ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</label>
          <.mn_select
            id={"def-src-#{d.id}"}
            name="definition[source_id]"
            value={d.source_id}
            options={@source_options}
          />
        </div>

        <div class="mn-field">
          <label>ᠬᠡᠷᠡᠭᠯᠡᠭᠡᠨ ᠦ ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</label>
          <input
            type="text"
            name="definition[usage_note]"
            class="mn-input"
            value={d.usage_note}
            data-mgl-ime
          />
        </div>

        <div class="mn-admin-actions">
          <button type="submit" class="mn-btn mn-btn-primary">ᠬᠠᠳᠠᠭᠠᠯᠠᠬᠤ</button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_definition"
            phx-value-id={d.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </form>

      <form id="definition-form" phx-submit="add_definition" class="mn-panel mn-panel--tint">
        <h2 class="mn-h2">ᠰᠢᠨ᠎ᠡ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠨᠡᠮᠡᠬᠦ</h2>

        <div class="mn-field">
          <label for={"new-def-text-#{@form_seq}"}>ᠲᠠᠶᠢᠯᠪᠤᠷᠢ</label>
          <textarea
            id={"new-def-text-#{@form_seq}"}
            name="definition[definition_text]"
            class="mn-textarea"
            rows="3"
            data-mgl-ime
            required
          ></textarea>
        </div>

        <div class="mn-field">
          <label>ᠦᠭᠡ ᠶᠢᠨ ᠠᠶᠢᠮᠠᠭ</label>
          <.mn_select
            id={"new-def-pos-#{@form_seq}"}
            name="definition[part_of_speech]"
            value=""
            options={@pos_options}
          />
        </div>

        <div class="mn-field">
          <label>ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</label>
          <.mn_select
            id={"new-def-src-#{@form_seq}"}
            name="definition[source_id]"
            value=""
            options={@source_options}
          />
        </div>

        <div class="mn-field">
          <label for={"new-def-note-#{@form_seq}"}>ᠬᠡᠷᠡᠭᠯᠡᠭᠡᠨ ᠦ ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</label>
          <input
            id={"new-def-note-#{@form_seq}"}
            type="text"
            name="definition[usage_note]"
            value=""
            class="mn-input"
            data-mgl-ime
          />
        </div>

        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    <% end %>
    """
  end

  attr :lemma, :map, default: nil
  attr :form_seq, :integer, required: true
  attr :tag_options, :list, required: true

  def forms_tab(assigns) do
    ~H"""
    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠪᠢᠴᠢᠯᠭᠡ ᠬᠡᠯᠪᠡᠷᠢ</h2>

      <div :if={((@lemma && @lemma.written_forms) || []) == []} class="mn-empty">
        ᠪᠢᠴᠢᠯᠭᠡ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ
      </div>

      <div :for={w <- (@lemma && @lemma.written_forms) || []} class="mn-entry-card">
        <div class="mn-card-head">{w.form_text}</div>
        <div class="mn-card-meta">
          <span class="mn-badge">{MnLabels.written_form_type(w.form_type)}</span>
          <.mn_status_badge status={w.review_status} kind={:review} />
        </div>
        <div class="mn-admin-actions">
          <button
            :if={w.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_written_form"
            phx-value-id={w.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_written_form"
            phx-value-id={w.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>

      <form id="written-form" phx-submit="add_written_form" class="mn-form-col">
        <div class="mn-field">
          <label for={"new-wf-text-#{@form_seq}"}>ᠬᠡᠯᠪᠡᠷᠢ</label>
          <input
            id={"new-wf-text-#{@form_seq}"}
            type="text"
            name="written_form[form_text]"
            value=""
            class="mn-input"
            data-mgl-ime
            required
          />
        </div>
        <div class="mn-field">
          <label>ᠲᠥᠷᠥᠯ</label>
          <.mn_select
            id={"written-form-type-select-#{@form_seq}"}
            name="written_form[form_type]"
            value="variant"
            options={MnLabels.written_form_type_options()}
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>

    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ</h2>

      <div :if={((@lemma && @lemma.morphological_forms) || []) == []} class="mn-empty">
        ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ
      </div>

      <div :for={m <- (@lemma && @lemma.morphological_forms) || []} class="mn-entry-card">
        <div class="mn-card-head">{m.form_text}</div>
        <div class="mn-card-meta">
          <.mn_status_badge status={m.review_status} kind={:review} />
          <span :if={m.grammatical_tag} class="mn-badge">
            {MnLabels.tag_label(m.grammatical_tag)}
          </span>
        </div>
        <div class="mn-admin-actions">
          <button
            :if={m.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_morph"
            phx-value-id={m.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_morph"
            phx-value-id={m.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>

      <form id="morph-form" phx-submit="add_morph" class="mn-form-col">
        <div class="mn-field">
          <label for={"new-morph-text-#{@form_seq}"}>ᠬᠡᠯᠪᠡᠷᠢ</label>
          <input
            id={"new-morph-text-#{@form_seq}"}
            type="text"
            name="morph[form_text]"
            value=""
            class="mn-input"
            data-mgl-ime
            required
          />
        </div>
        <div class="mn-field">
          <label>ᠬᠡᠯᠡ ᠵᠦᠢ ᠶᠢᠨ ᠲᠡᠮᠳᠡᠭ</label>
          <.mn_select
            id={"morph-tag-select-#{@form_seq}"}
            name="morph[grammatical_tag_id]"
            value=""
            options={@tag_options}
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>

    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ</h2>

      <div :if={((@lemma && @lemma.pronunciations) || []) == []} class="mn-empty">
        ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ
      </div>

      <div :for={p <- (@lemma && @lemma.pronunciations) || []} class="mn-entry-card">
        <div :if={p.notation} class="mn-card-head">{p.notation}</div>
        <div :if={p.ipa} class="mn-card-meta">
          <span class="mn-upright">{p.ipa}</span>
        </div>
        <div :if={p.audio_url} class="mn-admin-actions">
          <button
            id={"admin-audio-btn-#{p.id}"}
            type="button"
            class="pub-audio-btn"
            phx-hook="MnAudioPlayer"
            data-audio-src={p.audio_url}
            data-label-play="ᠰᠣᠨᠣᠰᠬᠤ"
            data-label-stop="ᠵᠣᠭᠰᠣᠭᠠᠬᠤ"
          >
            ᠰᠣᠨᠣᠰᠬᠤ
          </button>
        </div>
        <div :if={p.notes} class="mn-card-body">{p.notes}</div>
        <div class="mn-card-meta">
          <.mn_status_badge status={p.review_status} kind={:review} />
        </div>
        <div class="mn-admin-actions">
          <button
            :if={p.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_pronunciation"
            phx-value-id={p.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_pronunciation"
            phx-value-id={p.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>

      <form id="pronunciation-form" phx-submit="add_pronunciation" class="mn-form-col">
        <div class="mn-field">
          <label for={"new-pron-notation-#{@form_seq}"}>ᠳᠠᠭᠤᠳᠠᠯᠭ᠎ᠠ ᠶᠢᠨ ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</label>
          <input
            id={"new-pron-notation-#{@form_seq}"}
            type="text"
            name="pronunciation[notation]"
            value=""
            class="mn-input"
            data-mgl-ime
          />
        </div>
        <div class="mn-field">
          <label for={"new-pron-ipa-#{@form_seq}"}>ᠣᠯᠠᠨ ᠤᠯᠤᠰ ᠤᠨ ᠠᠪᠢᠶ᠎ᠠ</label>
          <input
            id={"new-pron-ipa-#{@form_seq}"}
            type="text"
            name="pronunciation[ipa]"
            value=""
            class="mn-input mn-input-latin"
          />
        </div>
        <div class="mn-field">
          <label for={"new-pron-audio-#{@form_seq}"}>ᠳᠠᠭᠤᠨ ᠤ ᠬᠣᠯᠪᠣᠭᠠᠰᠤ</label>
          <input
            id={"new-pron-audio-#{@form_seq}"}
            type="url"
            name="pronunciation[audio_url]"
            value=""
            class="mn-input mn-input-latin"
          />
        </div>
        <div class="mn-field">
          <label for={"new-pron-notes-#{@form_seq}"}>ᠲᠡᠮᠳᠡᠭᠯᠡᠯ</label>
          <input
            id={"new-pron-notes-#{@form_seq}"}
            type="text"
            name="pronunciation[notes]"
            value=""
            class="mn-input"
            data-mgl-ime
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>
    """
  end

  attr :entry, :map, required: true
  attr :sorted_definitions, :list, required: true
  attr :form_seq, :integer, required: true

  def context_tab(assigns) do
    assigns = assign(assigns, :sense_options, sense_options(assigns.sorted_definitions))

    ~H"""
    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠵᠢᠰᠢᠶ᠎ᠡ</h2>

      <div :if={(@entry.examples || []) == []} class="mn-empty">ᠵᠢᠰᠢᠶ᠎ᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <div :for={ex <- @entry.examples || []} class="mn-entry-card">
        <div class="mn-card-head">{ex.sentence_text}</div>
        <div :if={ex.translation_text} class="mn-card-body">{ex.translation_text}</div>
        <div class="mn-card-meta">
          <.mn_status_badge status={ex.review_status} kind={:review} />
        </div>
        <div class="mn-admin-actions">
          <button
            :if={ex.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_example"
            phx-value-id={ex.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_example"
            phx-value-id={ex.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>

      <form id="example-form" phx-submit="add_example" class="mn-form-col">
        <div class="mn-field">
          <label for={"new-ex-text-#{@form_seq}"}>ᠥᠭᠦᠯᠡᠪᠦᠷᠢ</label>
          <textarea
            id={"new-ex-text-#{@form_seq}"}
            name="example[sentence_text]"
            class="mn-textarea"
            rows="3"
            data-mgl-ime
            required
          ></textarea>
        </div>
        <div class="mn-field">
          <label>ᠲᠠᠶᠢᠯᠪᠤᠷᠢ ᠰᠣᠩᠭᠣᠬᠤ</label>
          <.mn_select
            id={"example-sense-select-#{length(@sorted_definitions)}-#{@form_seq}"}
            name="example[definition_id]"
            value=""
            options={@sense_options}
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>

    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠦᠭᠡ ᠶᠢᠨ ᠢᠵᠠᠭᠤᠷ</h2>

      <div :if={(@entry.etymologies || []) == []} class="mn-empty">ᠢᠵᠠᠭᠤᠷ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <div :for={et <- @entry.etymologies || []} class="mn-entry-card">
        <div class="mn-card-head">{et.etymology_text}</div>
        <div :if={et.origin_text || et.origin_language_code} class="mn-card-meta">
          <span :if={et.origin_language_code} class="mn-upright">{et.origin_language_code}</span>
          <span :if={et.origin_text}>{et.origin_text}</span>
        </div>
        <div class="mn-card-meta">
          <.mn_status_badge status={et.review_status} kind={:review} />
        </div>
        <div class="mn-admin-actions">
          <button
            :if={et.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_etymology"
            phx-value-id={et.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_etymology"
            phx-value-id={et.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>

      <form id="etymology-form" phx-submit="add_etymology" class="mn-form-col">
        <div class="mn-field">
          <label for={"new-et-text-#{@form_seq}"}>ᠢᠵᠠᠭᠤᠷ ᠤᠨ ᠲᠠᠶᠢᠯᠪᠤᠷᠢ</label>
          <textarea
            id={"new-et-text-#{@form_seq}"}
            name="etymology[etymology_text]"
            class="mn-textarea"
            rows="3"
            data-mgl-ime
            required
          ></textarea>
        </div>
        <div class="mn-field">
          <label for={"new-et-lang-#{@form_seq}"}>ᠡᠬᠢ ᠬᠡᠯᠡ ᠶᠢᠨ ᠺᠣᠳ</label>
          <input
            id={"new-et-lang-#{@form_seq}"}
            type="text"
            name="etymology[origin_language_code]"
            value=""
            class="mn-input mn-input-latin"
          />
        </div>
        <div class="mn-field">
          <label for={"new-et-origin-#{@form_seq}"}>ᠡᠬᠢ ᠦᠭᠡ</label>
          <input
            id={"new-et-origin-#{@form_seq}"}
            type="text"
            name="etymology[origin_text]"
            value=""
            class="mn-input"
            data-mgl-ime
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>
    """
  end

  attr :entry, :map, required: true
  attr :relations, :list, required: true
  attr :relation_query, :string, required: true
  attr :relation_targets, :list, required: true
  attr :relation_targets_ver, :integer, required: true
  attr :form_seq, :integer, required: true

  def relations_tab(assigns) do
    assigns = assign(assigns, :target_options, relation_target_options(assigns.relation_targets))

    ~H"""
    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ</h2>

      <div :if={@relations == []} class="mn-empty">ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <div :for={rel <- @relations} class="mn-entry-card">
        <% peer = relation_peer(rel, @entry.id) %>
        <div class="mn-card-head">{peer_lemma(peer) || (peer && peer.entry_code) || "—"}</div>
        <div class="mn-card-meta">
          <span class="mn-badge">{MnLabels.relation_type(rel.relation_type)}</span>
          <span :if={peer} class="mn-upright">{peer.entry_code}</span>
          <.mn_status_badge status={rel.review_status} kind={:review} />
        </div>
        <div class="mn-admin-actions">
          <.link :if={peer} navigate={~p"/admin/entries/#{peer.id}"} class="mn-btn">
            ᠨᠡᠭᠡᠭᠡᠬᠦ
          </.link>
          <button
            :if={rel.review_status != "approved"}
            type="button"
            class="mn-btn mn-btn-primary"
            phx-click="approve_relation"
            phx-value-id={rel.id}
          >
            ᠪᠠᠲᠤᠯᠠᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn mn-btn-subtle"
            phx-click="delete_relation"
            phx-value-id={rel.id}
            data-confirm="ᠤᠰᠠᠳᠬᠠᠬᠤ ᠤᠤ᠃"
          >
            ᠤᠰᠠᠳᠬᠠᠬᠤ
          </button>
        </div>
      </div>
    </section>

    <section class="mn-panel mn-panel--tint">
      <h2 class="mn-h2">ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠨᠡᠮᠡᠬᠦ</h2>

      <form
        phx-change="search_relation_targets"
        phx-submit="search_relation_targets"
        class="mn-form-col"
      >
        <div class="mn-field">
          <label for="relation-target-search">ᠵᠣᠷᠢᠭᠤᠯᠤᠭᠰᠠᠨ ᠦᠭᠡ ᠬᠠᠶᠢᠬᠤ</label>
          <input
            id="relation-target-search"
            type="text"
            name="target_search[q]"
            value={@relation_query}
            phx-debounce="250"
            class="mn-input"
            data-mgl-ime
            autocomplete="off"
          />
        </div>
      </form>

      <form id="relation-form" phx-submit="add_relation" class="mn-form-col">
        <div class="mn-field">
          <label>ᠬᠣᠯᠪᠣᠭᠠᠨ ᠤ ᠲᠥᠷᠥᠯ</label>
          <.mn_select
            id={"relation-type-select-#{@form_seq}"}
            name="relation[relation_type]"
            value="synonym"
            options={MnLabels.relation_type_options()}
          />
        </div>
        <div class="mn-field">
          <label>ᠵᠣᠷᠢᠭᠤᠯᠤᠭᠰᠠᠨ ᠦᠭᠡ</label>
          <.mn_select
            id={"relation-target-select-#{@relation_targets_ver}-#{@form_seq}"}
            name="relation[target_entry_id]"
            value=""
            options={@target_options}
          />
        </div>
        <button type="submit" class="mn-btn mn-btn-primary">ᠨᠡᠮᠡᠬᠦ</button>
      </form>
    </section>
    """
  end

  attr :revisions, :list, required: true

  def revisions_tab(assigns) do
    ~H"""
    <section class="mn-panel mn-panel--soft">
      <h2 class="mn-h2">ᠵᠠᠰᠠᠪᠤᠷᠢ ᠶᠢᠨ ᠲᠡᠦᠬᠡ</h2>

      <div :if={@revisions == []} class="mn-empty">ᠲᠡᠦᠬᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>

      <article :for={rev <- @revisions} class="mn-entry-card">
        <div class="mn-card-meta">
          <span class="mn-badge mn-upright">#{rev.revision_number}</span>
          <span class="mn-badge">{MnLabels.revision_summary(rev.change_summary)}</span>
          <span :if={rev.snapshot["status"]} class="mn-badge">
            {MnLabels.entry_status(rev.snapshot["status"])}
          </span>
        </div>
        <div class="mn-card-head">
          {snapshot_lemma_summary(rev.snapshot)}
        </div>
        <div class="mn-card-body">
          {snapshot_definition_summary(rev.snapshot)}
        </div>
        <div class="mn-card-meta">
          <span class="mn-upright">{Calendar.strftime(rev.inserted_at, "%Y-%m-%d %H:%M")}</span>
        </div>
      </article>
    </section>
    """
  end

  defp relation_peer(rel, current_entry_id) do
    if rel.source_entry_id == current_entry_id, do: rel.target_entry, else: rel.source_entry
  end

  defp peer_lemma(nil), do: nil

  defp peer_lemma(entry) do
    case Mdictionary.Lexicon.primary_lemma(entry) do
      %{lemma_text: text} when is_binary(text) and text != "" -> text
      _ -> nil
    end
  end

  defp sense_options(definitions) do
    [
      {"—", ""}
      | Enum.map(definitions, fn d ->
          {"#{d.sense_number}. #{String.slice(d.definition_text || "", 0, 24)}", d.id}
        end)
    ]
  end

  defp relation_target_options(targets) do
    [
      {"—", ""}
      | Enum.map(targets, fn t ->
          label = if t.lemma_text, do: "#{t.lemma_text} (#{t.entry_code})", else: t.entry_code
          {label, t.id}
        end)
    ]
  end

  # Supports both legacy v1 snapshots (lists of strings) and v2 structured snapshots.
  defp snapshot_lemma_summary(snapshot) when is_map(snapshot) do
    (snapshot["lemmas"] || [])
    |> Enum.map(fn
      %{"lemma_text" => text} -> text
      text when is_binary(text) -> text
      _ -> nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.join("᠂ ")
  end

  defp snapshot_lemma_summary(_), do: "—"

  defp snapshot_definition_summary(snapshot) when is_map(snapshot) do
    (snapshot["definitions"] || [])
    |> Enum.map(fn
      %{"definition_text" => text} -> text
      text when is_binary(text) -> text
      _ -> nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ᠃ ")
  end

  defp snapshot_definition_summary(_), do: ""
end
