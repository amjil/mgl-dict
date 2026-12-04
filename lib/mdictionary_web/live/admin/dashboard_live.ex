defmodule MdictionaryWeb.Admin.DashboardLive do
  use MdictionaryWeb, :live_view

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Imports
  alias Mdictionary.Lexicon

  @impl true
  def mount(_params, _session, socket) do
    counts = Lexicon.entry_status_counts()

    can_manage =
      AuthAdapter.authorize_scopes(socket.assigns[:current_scopes] || [], "dictionary:manage") ==
        :ok

    {:ok,
     assign(socket,
       page_title: "ᠨᠡᠶᠢᠲᠡ",
       counts: counts,
       can_manage: can_manage,
       recent_batches: if(can_manage, do: Imports.list_batches(limit: 5), else: [])
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.mn_shell active={:dashboard} current_scopes={@current_scopes} flash={@flash}>
      <header class="mn-header-col">
        <h1 class="mn-h1">ᠲᠣᠯᠢ ᠵᠠᠰᠠᠭᠤᠷᠢ</h1>
        <p class="mn-subtitle">ᠨᠡᠶᠢᠲᠡ ᠪᠠᠶᠢᠳᠠᠯ</p>
        <div class="mn-admin-actions">
          <.link :if={@can_manage} navigate={~p"/admin/entries/new"} class="mn-btn mn-btn-primary">
            ᠰᠢᠨ᠎ᠡ ᠦᠭᠡ
          </.link>
          <.link navigate={~p"/admin/reviews"} class="mn-btn mn-btn-purple">
            ᠰᠢᠨᠵᠢᠯᠭᠡ
          </.link>
          <.link :if={@can_manage} navigate={~p"/admin/imports"} class="mn-btn">
            ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ
          </.link>
          <.link :if={@can_manage} navigate={~p"/admin/sources"} class="mn-btn">
            ᠡᠬᠢ ᠰᠤᠷᠪᠤᠯᠵᠢ
          </.link>
        </div>
      </header>

      <section class="mn-stat-grid">
        <.stat_card
          label="ᠪᠦᠭᠦᠳᠡ"
          value={@counts.total}
          navigate={if @can_manage, do: ~p"/admin/entries"}
        />

        <.stat_card
          label="ᠨᠣᠣᠷᠣᠭ"
          value={@counts.draft}
          navigate={if @can_manage, do: ~p"/admin/entries?status=draft"}
        />

        <.stat_card
          label="ᠰᠢᠨᠵᠢᠯᠡᠬᠦ"
          value={@counts.pending_review}
          navigate={~p"/admin/reviews"}
        />

        <.stat_card
          label="ᠨᠡᠶᠢᠲᠡᠯᠡᠭᠰᠡᠨ"
          value={@counts.published}
          navigate={if @can_manage, do: ~p"/admin/entries?status=published"}
        />

        <.stat_card
          label="ᠪᠤᠴᠠᠭᠠᠭᠰᠠᠨ"
          value={@counts.rejected}
          navigate={if @can_manage, do: ~p"/admin/entries?status=rejected"}
        />
      </section>

      <section :if={@can_manage and @recent_batches != []} class="mn-panel mn-panel--soft">
        <h2 class="mn-h2">ᠰᠡᠭᠦᠯ ᠦᠨ ᠣᠷᠤᠭᠤᠯᠤᠯᠲᠠ</h2>
        <div :for={batch <- @recent_batches} class="mn-entry-card">
          <div class="mn-card-head">{batch.name}</div>
          <div class="mn-card-meta">
            <.mn_status_badge status={batch.status} kind={:import} />
            <span class="mn-upright">{batch.stats["valid"] || 0} / {batch.stats["rows"] || 0}</span>
          </div>
          <.link navigate={~p"/admin/imports/#{batch.id}"} class="mn-btn">ᠨᠡᠭᠡᠭᠡᠬᠦ</.link>
        </div>
      </section>
    </.mn_shell>
    """
  end

  attr :label, :string, required: true
  attr :value, :integer, required: true
  attr :navigate, :string, default: nil

  defp stat_card(%{navigate: nil} = assigns) do
    ~H"""
    <div class="mn-stat-card mn-stat-card--static">
      <span class="mn-stat-label">{@label}</span>
      <span class="mn-stat-value mn-upright">{@value}</span>
    </div>
    """
  end

  defp stat_card(assigns) do
    ~H"""
    <.link navigate={@navigate} class="mn-stat-card">
      <span class="mn-stat-label">{@label}</span>
      <span class="mn-stat-value mn-upright">{@value}</span>
    </.link>
    """
  end
end
