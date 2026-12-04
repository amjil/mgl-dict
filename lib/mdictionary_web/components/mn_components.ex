defmodule MdictionaryWeb.MnComponents do
  @moduledoc """
  Traditional Mongolian admin shell and vertical-lr UI components
  built on top of `mgl-common-ui` and `mgl-web-ime`.
  """
  use Phoenix.Component
  use MdictionaryWeb, :verified_routes

  alias Mdictionary.Accounts.AuthAdapter
  alias MdictionaryWeb.MnLabels
  alias Phoenix.LiveView.JS

  attr :active, :atom, default: :dashboard
  attr :current_scopes, :list, default: []
  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def mn_shell(assigns) do
    assigns =
      assign(
        assigns,
        :can_manage,
        AuthAdapter.authorize_scopes(assigns.current_scopes || [], "dictionary:manage") == :ok
      )

    ~H"""
    <div class="mn-shell">
      <aside class="mn-rail">
        <div class="mn-rail-group">
          <.link navigate={~p"/admin"} class="mn-rail-brand">ᠮᠣᠩᠭᠣᠯ ᠲᠣᠯᠢ</.link>

          <.link
            navigate={~p"/admin"}
            class={["mn-rail-link", @active == :dashboard && "mn-rail-link--active"]}
          >
            ᠨᠡᠶᠢᠲᠡ
          </.link>

          <.link
            :if={@can_manage}
            navigate={~p"/admin/entries"}
            class={["mn-rail-link", @active == :entries && "mn-rail-link--active"]}
          >
            ᠦᠭᠡᠰ
          </.link>

          <.link
            navigate={~p"/admin/reviews"}
            class={["mn-rail-link", @active == :reviews && "mn-rail-link--active"]}
          >
            ᠰᠢᠨᠵᠢᠯᠭᠡ
          </.link>

          <.link
            :if={@can_manage}
            navigate={~p"/admin/imports"}
            class={["mn-rail-link", @active == :imports && "mn-rail-link--active"]}
          >
            ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ
          </.link>

          <.link
            :if={@can_manage}
            navigate={~p"/admin/sources"}
            class={["mn-rail-link", @active == :sources && "mn-rail-link--active"]}
          >
            ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ
          </.link>

          <.link
            :if={@can_manage}
            navigate={~p"/admin/quality"}
            class={["mn-rail-link", @active == :quality && "mn-rail-link--active"]}
          >
            ᠴᠢᠨᠠᠷ
          </.link>
        </div>

        <div class="mn-rail-group">
          <button
            id="mn-ime-mode-toggle"
            type="button"
            class="mn-ime-rail-btn"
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

          <.link navigate={~p"/"} class="mn-rail-link">ᠲᠣᠯᠢ</.link>

          <.link href={~p"/auth/logout"} method="delete" class="mn-rail-link">
            ᠭᠠᠷᠬᠤ
          </.link>
        </div>
      </aside>

      <main class="mn-surface" data-mn-drag phx-hook="MongolianScroll" id="mn-surface">
        <div class="mn-surface-inner mn-columns">
          {render_slot(@inner_block)}
        </div>
      </main>

      <div class="mn-overlay mn-toast-stack" aria-live="polite">
        <div
          :if={msg = Phoenix.Flash.get(@flash, :info)}
          id="mn-flash-info"
          class="mn-toast"
          role="status"
          phx-click={JS.push("lv:clear-flash", value: %{key: :info})}
        >
          {msg}
        </div>
        <div
          :if={msg = Phoenix.Flash.get(@flash, :error)}
          id="mn-flash-error"
          class="mn-toast mn-toast--error"
          role="alert"
          phx-click={JS.push("lv:clear-flash", value: %{key: :error})}
        >
          {msg}
        </div>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :name, :string, required: true
  attr :value, :any, default: ""
  attr :options, :list, required: true
  attr :required, :boolean, default: false

  def mn_select(assigns) do
    assigns = assign(assigns, :str_value, to_string(assigns.value || ""))

    # Native `required` is intentionally omitted on the visually hidden <select>
    # enhanced by `mgl-common-ui` to avoid Chromium "not focusable" submit blocks;
    # required fields are enforced server-side.
    ~H"""
    <div
      id={@id}
      class="mn-select-host"
      phx-hook="MnSelect"
      phx-update="ignore"
      data-portal
      data-value={@str_value}
      aria-required={if @required, do: "true", else: nil}
    >
      <select name={@name} class="mn-select">
        <option
          :for={{label, opt_value} <- @options}
          value={opt_value}
          selected={to_string(opt_value) == @str_value}
        >
          {label}
        </option>
      </select>
    </div>
    """
  end

  attr :status, :string, required: true
  attr :kind, :atom, default: :entry

  def mn_status_badge(assigns) do
    label =
      case assigns.kind do
        :entry -> MnLabels.entry_status(assigns.status)
        :review -> MnLabels.review_status(assigns.status)
        :import -> MnLabels.import_status(assigns.status)
        :record -> MnLabels.record_status(assigns.status)
      end

    assigns = assign(assigns, :label, label)

    ~H"""
    <span class={["mn-badge", "mn-badge--#{@status}"]}>{@label}</span>
    """
  end

  attr :page, :integer, required: true
  attr :total_pages, :integer, required: true
  attr :total, :integer, required: true
  attr :has_more, :boolean, required: true
  attr :event, :string, default: "page"

  def mn_pagination(assigns) do
    ~H"""
    <div :if={@total > 0} class="mn-panel mn-panel--soft">
      <div class="mn-card-meta">
        <span class="mn-upright">{@page} / {@total_pages}</span>
        <span>({@total})</span>
      </div>
      <div class="mn-admin-actions">
        <button
          :if={@page > 1}
          type="button"
          class="mn-btn"
          phx-click={@event}
          phx-value-page={@page - 1}
        >
          ᠥᠮᠨ᠎ᠡ
        </button>
        <button
          :if={@has_more}
          type="button"
          class="mn-btn"
          phx-click={@event}
          phx-value-page={@page + 1}
        >
          ᠳᠠᠷᠠᠭ᠎ᠠ
        </button>
      </div>
    </div>
    """
  end
end
