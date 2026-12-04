defmodule MdictionaryWeb.Public.DictionaryComponents do
  @moduledoc """
  Stateless vertical-lr presentation components for the public Traditional Mongolian dictionary.
  """
  use Phoenix.Component
  use MdictionaryWeb, :verified_routes

  alias Mdictionary.Lexicon
  alias MdictionaryWeb.MnLabels

  attr :has_entry, :boolean, default: false
  attr :can_admin, :boolean, default: false
  attr :back_path, :string, required: true
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def public_shell(assigns) do
    ~H"""
    <div
      class="pub-shell"
      data-has-entry={to_string(@has_entry)}
      id="pub-shell"
      phx-hook="MnSearchFocus"
    >
      <aside class="pub-nav" aria-label="ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ">
        <div class="pub-nav-group">
          <.link patch={~p"/"} class="pub-brand" title="ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ">
            <span class="pub-brand-mark" aria-hidden="true">ᠮ</span>
            <span class="pub-brand-text">ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</span>
          </.link>

          <.link
            :if={@has_entry}
            patch={@back_path}
            class="pub-nav-btn pub-nav-btn--mobile-back"
          >
            ᠪᠤᠴᠠᠬᠤ
          </.link>

          <button
            type="button"
            class="pub-nav-btn"
            phx-click="random_entry"
            title="ᠰᠠᠨᠠᠮᠰᠠᠷᠭᠦᠢ ᠦᠭᠡ"
          >
            ᠰᠠᠨᠠᠮᠰᠠᠷᠭᠦᠢ
          </button>
        </div>

        <div class="pub-nav-group">
          <button
            id="pub-ime-mode-toggle"
            type="button"
            class="mn-ime-rail-btn pub-ime-btn"
            phx-hook="MglImeToggle"
            phx-update="ignore"
            data-ime-toggle
            data-ime-builtin="true"
            data-label-builtin="ᠳᠣᠲᠤᠭᠠᠳᠤ"
            data-label-system="ᠰᠢᠰᠲ᠋ᠧᠮ"
            title="Cmd/Ctrl+Shift+M"
          >
            ᠳᠣᠲᠤᠭᠠᠳᠤ
          </button>

          <.link :if={@can_admin} navigate={~p"/admin"} class="pub-nav-btn pub-nav-btn--subtle">
            ᠵᠠᠰᠠᠭᠤᠷᠢ
          </.link>
        </div>
      </aside>

      <main class="pub-main">
        <div class="mn-surface pub-surface" data-mn-drag phx-hook="MongolianScroll" id="pub-surface">
          <div class="pub-surface-inner">
            {render_slot(@inner_block)}
          </div>
        </div>
      </main>

      <div class="mn-overlay mn-toast-stack" aria-live="polite">
        <div
          :if={msg = Phoenix.Flash.get(@flash, :info)}
          id="pub-flash-info"
          class="mn-toast"
          role="status"
          phx-click={Phoenix.LiveView.JS.push("lv:clear-flash", value: %{key: :info})}
        >
          {msg}
        </div>
        <div
          :if={msg = Phoenix.Flash.get(@flash, :error)}
          id="pub-flash-error"
          class="mn-toast mn-toast--error"
          role="alert"
          phx-click={Phoenix.LiveView.JS.push("lv:clear-flash", value: %{key: :error})}
        >
          {msg}
        </div>
      </div>
    </div>
    """
  end

  attr :q, :string, required: true
  attr :match, :string, required: true
  attr :published_count, :integer, required: true
  attr :has_query, :boolean, required: true
  attr :result_count, :integer, required: true

  def search_column(assigns) do
    ~H"""
    <section class="pub-search-col">
      <header class="pub-hero">
        <h1 class="pub-hero-title">ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</h1>
        <p class="pub-hero-sub">ᠤᠯᠠᠮᠵᠢᠯᠠᠯᠲᠤ ᠮᠣᠩᠭᠣᠯ ᠪᠢᠴᠢᠭ ᠦᠨ ᠲᠣᠯᠢ</p>
        <div class="pub-corpus-pill">
          <span class="pub-corpus-dot" aria-hidden="true"></span>
          <span class="mn-upright">{@published_count}</span>
          <span>ᠦᠭᠡ</span>
        </div>
      </header>

      <form
        id="pub-search-form"
        phx-change="search"
        phx-submit="search"
        class="pub-search-form"
        role="search"
      >
        <div class="pub-search-box">
          <input
            id="pub-search-input"
            type="text"
            name="search[q]"
            value={@q}
            placeholder="ᠦᠭᠡ ᠬᠠᠶᠢᠬᠤ…"
            phx-debounce="260"
            class="pub-search-input"
            data-mgl-ime
            autocomplete="off"
            aria-label="ᠦᠭᠡ ᠬᠠᠶᠢᠬᠤ"
          />
          <button
            :if={@has_query}
            type="button"
            class="pub-clear-btn"
            phx-click="clear_search"
            aria-label="ᠴᠡᠪᠡᠷᠯᠡᠬᠦ"
          >
            ×
          </button>
        </div>

        <input type="hidden" name="search[match]" value={@match} />

        <div
          class="pub-mode-bar"
          role="tablist"
          aria-label="ᠬᠠᠶᠢᠯᠲᠠ ᠶᠢᠨ ᠠᠷᠭ᠎ᠠ"
        >
          <button
            :for={{label, code} <- MnLabels.search_mode_options()}
            type="button"
            role="tab"
            aria-selected={to_string(@match == code)}
            phx-click="set_match"
            phx-value-match={code}
            class={["pub-mode-pill", @match == code && "pub-mode-pill--active"]}
          >
            {label}
          </button>
        </div>

        <div class="pub-search-actions">
          <button type="submit" class="mn-btn mn-btn-primary pub-search-submit">
            ᠬᠠᠶᠢᠬᠤ
          </button>
          <button
            type="button"
            class="mn-btn pub-random-btn"
            phx-click="random_entry"
          >
            ᠰᠠᠨᠠᠮᠰᠠᠷᠭᠦᠢ ᠦᠭᠡ
          </button>
        </div>

        <div :if={@has_query} class="pub-result-summary">
          <span>ᠦᠷ᠎ᠡ ᠳ᠋ᠦᠩ</span>
          <span class="mn-upright">{@result_count}</span>
        </div>
      </form>
    </section>
    """
  end

  attr :results, :list, required: true
  attr :morph_candidates, :list, required: true
  attr :selected_id, :string, default: nil
  attr :q, :string, required: true
  attr :match, :string, required: true
  attr :has_more, :boolean, default: false

  def results_column(assigns) do
    ~H"""
    <section class="pub-results-col" aria-label="ᠦᠷ᠎ᠡ ᠳ᠋ᠦᠩ">
      <div :if={@morph_candidates != []} class="pub-morph-banner">
        <div class="pub-section-label">ᠬᠡᠯᠪᠡᠷᠢ ᠶᠢᠨ ᠵᠠᠳᠠᠯᠭ᠎ᠠ</div>
        <div class="pub-morph-chips">
          <.link
            :for={cand <- @morph_candidates}
            patch={entry_path(cand.entry_id, @q, @match)}
            class="pub-morph-chip"
          >
            <span class="pub-morph-lemma">{cand.lemma}</span>
            <span :if={cand.grammatical_tag_label_mn || cand.grammatical_tag} class="pub-chip-tag">
              {cand.grammatical_tag_label_mn || cand.grammatical_tag}
            </span>
          </.link>
        </div>
      </div>

      <div :if={@results == []} class="pub-empty-card">
        <div class="pub-empty-title">ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ</div>
        <p class="pub-empty-hint">ᠥᠭᠡᠷ᠎ᠡ ᠪᠢᠴᠢᠯᠭᠡ ᠪᠤᠶᠤ ᠡᠬᠢᠯᠡᠯ ᠢᠶᠡᠷ ᠬᠠᠶᠢᠵᠤ ᠦᠵᠡᠭᠡᠷᠡᠢ</p>
        <div class="pub-empty-actions">
          <button type="button" class="mn-btn mn-btn-subtle" phx-click="clear_search">
            ᠴᠡᠪᠡᠷᠯᠡᠬᠦ
          </button>
          <button type="button" class="mn-btn" phx-click="random_entry">
            ᠰᠠᠨᠠᠮᠰᠠᠷᠭᠦᠢ ᠦᠭᠡ
          </button>
        </div>
      </div>

      <.link
        :for={hit <- @results}
        patch={entry_path(hit.id, @q, @match)}
        class={["pub-hit-card", @selected_id == hit.id && "pub-hit-card--active"]}
      >
        <div class="pub-hit-head">
          <span class="pub-hit-lemma">{hit.lemma}</span>
          <span :if={hit.verified} class="pub-verified-dot" title="ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ">
          </span>
        </div>

        <div class="pub-hit-meta">
          <span :if={hit.part_of_speech} class="pub-pill pub-pill--pos">
            {MnLabels.pos_code(hit.part_of_speech)}
          </span>
          <span
            :if={hit.match_type not in ["exact", "nfc", "search_key"]}
            class="pub-pill pub-pill--match"
          >
            {MnLabels.match_type(hit.match_type)}
          </span>
        </div>

        <div
          :if={hit.matched_form && hit.matched_form != hit.lemma}
          class="pub-hit-matched"
        >
          {hit.matched_form}
        </div>

        <p :if={hit.short_definition} class="pub-hit-def">
          {hit.short_definition}
        </p>
      </.link>

      <div :if={@has_more} class="pub-more-hint">
        ᠨᠠᠷᠢᠪᠴᠢᠯᠠᠨ ᠬᠠᠶᠢᠭᠠᠷᠠᠢ
      </div>
    </section>
    """
  end

  attr :entries, :list, required: true

  def discover_column(assigns) do
    ~H"""
    <section class="pub-discover-col" aria-label="ᠰᠢᠯᠢᠳᠡᠭ ᠦᠭᠡᠰ">
      <div class="pub-discover-head">
        <h2 class="pub-section-title">ᠰᠢᠯᠢᠳᠡᠭ ᠦᠭᠡᠰ</h2>
        <p class="pub-discover-note">ᠰᠣᠩᠭᠣᠨ ᠦᠵᠡᠬᠦ ᠦᠭᠡᠰ</p>
      </div>

      <div :if={@entries == []} class="pub-empty-card">
        <div class="pub-empty-title">ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ ᠦᠭᠡ ᠪᠠᠶᠢᠬᠤ ᠦᠭᠡᠢ</div>
      </div>

      <.link
        :for={entry <- @entries}
        patch={~p"/entries/#{entry.id}"}
        class="pub-featured-card"
      >
        <% lemma = Lexicon.primary_lemma(entry) %>
        <% first_def = Enum.min_by(entry.definitions || [], & &1.sense_number, fn -> nil end) %>

        <div class="pub-hit-head">
          <span class="pub-featured-lemma">{(lemma && lemma.lemma_text) || "—"}</span>
          <span
            :if={entry.is_verified}
            class="pub-verified-dot"
            title="ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ"
          >
          </span>
        </div>

        <div :if={first_def && first_def.part_of_speech} class="pub-hit-meta">
          <span class="pub-pill pub-pill--pos">
            {MnLabels.pos_label(first_def.part_of_speech)}
          </span>
        </div>

        <p :if={first_def} class="pub-hit-def">
          {truncate(first_def.definition_text, 72)}
        </p>
      </.link>
    </section>
    """
  end

  attr :entry, :map, required: true
  attr :relations, :list, required: true
  attr :q, :string, required: true
  attr :match, :string, required: true
  attr :back_path, :string, required: true

  def entry_sheet(assigns) do
    lemma = Lexicon.primary_lemma(assigns.entry)
    definitions = Enum.sort_by(assigns.entry.definitions || [], & &1.sense_number)
    examples = assigns.entry.examples || []
    examples_by_def = Enum.group_by(examples, & &1.definition_id)
    general_examples = Map.get(examples_by_def, nil, [])

    pronunciations =
      (assigns.entry.lemmas || [])
      |> Enum.flat_map(&(&1.pronunciations || []))

    written_forms =
      (assigns.entry.lemmas || [])
      |> Enum.flat_map(&(&1.written_forms || []))

    morph_forms =
      (assigns.entry.lemmas || [])
      |> Enum.flat_map(&(&1.morphological_forms || []))

    sources =
      (assigns.entry.entry_sources || [])
      |> Enum.map(& &1.source)
      |> Enum.reject(&is_nil/1)

    assigns =
      assigns
      |> assign(:lemma, lemma)
      |> assign(:definitions, definitions)
      |> assign(:examples_by_def, examples_by_def)
      |> assign(:general_examples, general_examples)
      |> assign(:pronunciations, pronunciations)
      |> assign(:written_forms, written_forms)
      |> assign(:morph_forms, morph_forms)
      |> assign(:etymologies, assigns.entry.etymologies || [])
      |> assign(:sources, sources)

    ~H"""
    <article class="pub-entry-sheet" id={"pub-entry-#{@entry.id}"} phx-hook="MnEntryScroll">
      <%!-- 1. Headword masthead --%>
      <header class="pub-entry-masthead">
        <div class="pub-masthead-top">
          <h2 class="pub-entry-title">{(@lemma && @lemma.lemma_text) || "—"}</h2>
          <span :if={@entry.is_verified} class="pub-pill pub-pill--verified">
            ᠪᠠᠲᠤᠯᠠᠭᠰᠠᠨ
          </span>
        </div>

        <div :if={@pronunciations != []} class="pub-pron-list">
          <div :for={p <- @pronunciations} class="pub-pron-item">
            <span :if={p.notation} class="pub-pron-notation">{p.notation}</span>
            <span :if={p.ipa} class="pub-pron-ipa mn-upright">/{p.ipa}/</span>
            <button
              :if={safe_http_url?(p.audio_url)}
              id={"audio-btn-#{p.id}"}
              type="button"
              class="pub-audio-btn"
              phx-hook="MnAudioPlayer"
              data-audio-src={p.audio_url}
              data-label-play="ᠰᠣᠨᠣᠰᠬᠤ"
              data-label-stop="ᠵᠣᠭᠰᠣᠭᠠᠬᠤ"
            >
              ᠰᠣᠨᠣᠰᠬᠤ
            </button>
            <span :if={p.notes} class="pub-pron-note">{p.notes}</span>
          </div>
        </div>

        <div :if={@written_forms != []} class="pub-variants-row">
          <span class="pub-section-label">ᠪᠢᠴᠢᠯᠭᠡ ᠬᠤᠪᠢᠯᠪᠤᠷᠢ</span>
          <div class="pub-chip-list">
            <span :for={w <- @written_forms} class="pub-variant-chip">
              <span>{w.form_text}</span>
              <span class="pub-chip-tag">{MnLabels.written_form_type(w.form_type)}</span>
            </span>
          </div>
        </div>

        <div class="pub-masthead-actions">
          <button
            :if={@lemma && @lemma.lemma_text}
            id={"copy-lemma-#{@entry.id}"}
            type="button"
            class="pub-action-pill"
            phx-hook="MnCopyButton"
            data-copy-text={@lemma.lemma_text}
            data-label-idle="ᠬᠠᠭᠤᠯᠬᠤ"
            data-label-done="ᠬᠠᠭᠤᠯᠤᠭᠳᠠᠯ᠎ᠠ"
          >
            ᠬᠠᠭᠤᠯᠬᠤ
          </button>

          <button
            id={"copy-link-#{@entry.id}"}
            type="button"
            class="pub-action-pill"
            phx-hook="MnCopyButton"
            data-copy-url="true"
            data-label-idle="ᠬᠣᠯᠪᠣᠭᠠᠰᠤ"
            data-label-done="ᠬᠠᠭᠤᠯᠤᠭᠳᠠᠯ᠎ᠠ"
          >
            ᠬᠣᠯᠪᠣᠭᠠᠰᠤ
          </button>

          <.link patch={@back_path} class="pub-action-pill pub-action-pill--back">
            ᠪᠤᠴᠠᠬᠤ
          </.link>
        </div>
      </header>

      <%!-- 2. Senses & linked examples --%>
      <section :if={@definitions != []} class="pub-entry-section">
        <h3 class="pub-section-label">ᠲᠠᠶᠢᠯᠪᠤᠷᠢ</h3>

        <div :for={d <- @definitions} class="pub-sense-block">
          <div class="pub-sense-head">
            <span class="pub-sense-num mn-upright">{d.sense_number}</span>
            <span :if={d.part_of_speech} class="pub-pill pub-pill--pos">
              {MnLabels.pos_label(d.part_of_speech)}
            </span>
          </div>

          <p class="pub-sense-text">{d.definition_text}</p>

          <p :if={d.usage_note} class="pub-usage-note">{d.usage_note}</p>

          <% linked_examples = Map.get(@examples_by_def, d.id, []) %>
          <div :if={linked_examples != []} class="pub-sense-examples">
            <blockquote :for={ex <- linked_examples} class="pub-example-quote">
              <p class="pub-example-sentence">{ex.sentence_text}</p>
              <p :if={ex.translation_text} class="pub-example-trans">{ex.translation_text}</p>
            </blockquote>
          </div>
        </div>
      </section>

      <%!-- 3. General examples --%>
      <section :if={@general_examples != []} class="pub-entry-section">
        <h3 class="pub-section-label">ᠵᠢᠰᠢᠶ᠎ᠡ</h3>
        <blockquote :for={ex <- @general_examples} class="pub-example-quote">
          <p class="pub-example-sentence">{ex.sentence_text}</p>
          <p :if={ex.translation_text} class="pub-example-trans">{ex.translation_text}</p>
        </blockquote>
      </section>

      <%!-- 4. Approved morphological forms --%>
      <section :if={@morph_forms != []} class="pub-entry-section">
        <h3 class="pub-section-label">ᠦᠭᠡ ᠶᠢᠨ ᠬᠡᠯᠪᠡᠷᠢ</h3>
        <div class="pub-chip-list">
          <span :for={m <- @morph_forms} class="pub-morph-card">
            <span class="pub-morph-form">{m.form_text}</span>
            <span :if={m.grammatical_tag} class="pub-chip-tag">
              {MnLabels.tag_label(m.grammatical_tag)}
            </span>
          </span>
        </div>
      </section>

      <%!-- 5. Approved etymologies --%>
      <section :if={@etymologies != []} class="pub-entry-section">
        <h3 class="pub-section-label">ᠦᠭᠡ ᠶᠢᠨ ᠢᠵᠠᠭᠤᠷ</h3>
        <div :for={et <- @etymologies} class="pub-etymology-card">
          <div :if={et.origin_language_code || et.origin_text} class="pub-etymology-origin">
            <span :if={et.origin_language_code} class="pub-pill mn-upright">
              {et.origin_language_code}
            </span>
            <span :if={et.origin_text} class="pub-etymology-word">{et.origin_text}</span>
          </div>
          <p class="pub-etymology-text">{et.etymology_text}</p>
        </div>
      </section>

      <%!-- 6. Approved relations to published peers --%>
      <section :if={@relations != []} class="pub-entry-section">
        <h3 class="pub-section-label">ᠬᠣᠯᠪᠣᠭ᠎ᠠ ᠦᠭᠡ</h3>
        <div class="pub-chip-list">
          <%= for rel <- @relations, peer = relation_peer(rel, @entry.id), not is_nil(peer) do %>
            <.link patch={entry_path(peer.id, @q, @match)} class="pub-relation-chip">
              <span class="pub-relation-word">{peer_label(peer)}</span>
              <span class="pub-chip-tag">{MnLabels.relation_type(rel.relation_type)}</span>
            </.link>
          <% end %>
        </div>
      </section>

      <%!-- 7. Attribution colophon --%>
      <footer :if={@sources != []} class="pub-entry-section pub-colophon">
        <h3 class="pub-section-label">ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ</h3>
        <div :for={src <- @sources} class="pub-source-item">
          <span class="pub-source-name">{src.name}</span>
          <span :if={src.publication_year} class="mn-upright">{src.publication_year}</span>
          <%= if safe_http_url?(src.license_url) do %>
            <a
              href={src.license_url}
              target="_blank"
              rel="noopener noreferrer"
              class="pub-source-license mn-upright"
            >
              {src.license_code}
            </a>
          <% else %>
            <span class="pub-source-license mn-upright">{src.license_code}</span>
          <% end %>
        </div>
      </footer>
    </article>
    """
  end

  attr :back_path, :string, required: true

  def entry_not_found(assigns) do
    ~H"""
    <section class="pub-entry-sheet pub-entry-sheet--empty">
      <div class="pub-empty-title">ᠦᠭᠡ ᠣᠯᠳᠠᠭᠰᠠᠨ ᠦᠭᠡᠢ</div>
      <p class="pub-empty-hint">ᠡᠨᠡ ᠦᠭᠡ ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠳᠡᠭᠡᠳᠦᠢ ᠪᠤᠶᠤ ᠤᠰᠠᠳᠬᠠᠭᠳᠠᠭᠰᠠᠨ ᠪᠠᠶᠢᠵᠤ ᠪᠣᠯᠤᠨ᠎ᠠ</p>
      <div class="pub-empty-actions">
        <.link patch={@back_path} class="mn-btn mn-btn-primary">ᠪᠤᠴᠠᠬᠤ</.link>
        <button type="button" class="mn-btn" phx-click="random_entry">
          ᠰᠠᠨᠠᠮᠰᠠᠷᠭᠦᠢ ᠦᠭᠡ
        </button>
      </div>
    </section>
    """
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

  defp relation_peer(rel, current_entry_id) do
    if rel.source_entry_id == current_entry_id, do: rel.target_entry, else: rel.source_entry
  end

  defp peer_label(entry) do
    case Lexicon.primary_lemma(entry) do
      %{lemma_text: text} when is_binary(text) and text != "" -> text
      _ -> entry.entry_code
    end
  end

  defp safe_http_url?(url) when is_binary(url) do
    case URI.parse(String.trim(url)) do
      %URI{scheme: scheme, host: host}
      when is_binary(scheme) and is_binary(host) and host != "" ->
        String.downcase(scheme) in ["http", "https"]

      _ ->
        false
    end
  end

  defp safe_http_url?(_), do: false

  defp truncate(text, max) when is_binary(text) do
    if String.length(text) <= max, do: text, else: String.slice(text, 0, max) <> "…"
  end

  defp truncate(_, _), do: nil
end
