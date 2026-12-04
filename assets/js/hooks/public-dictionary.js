/**
 * Client-side hooks for the public Traditional Mongolian dictionary:
 *   - MnAudioPlayer: plays pronunciation audio with single-active playback
 *   - MnCopyButton: copies lemma text or current URL with brief visual confirmation
 *   - MnEntryScroll: scrolls the reading canvas to the entry sheet when it mounts
 *   - MnSearchFocus: "/" focuses the vertical search box; handles server clear event
 */

let currentAudio = null
let currentAudioButton = null

function stopCurrentAudio() {
  if (currentAudio) {
    currentAudio.pause()
    currentAudio.currentTime = 0
    currentAudio = null
  }
  if (currentAudioButton) {
    currentAudioButton.dataset.playing = "false"
    const idle = currentAudioButton.dataset.labelPlay
    if (idle) currentAudioButton.textContent = idle
    currentAudioButton = null
  }
}

export const MnAudioPlayer = {
  mounted() {
    this._onClick = () => {
      const src = this.el.dataset.audioSrc
      if (!src) return

      if (currentAudioButton === this.el && currentAudio) {
        stopCurrentAudio()
        return
      }

      stopCurrentAudio()
      const audio = new Audio(src)
      currentAudio = audio
      currentAudioButton = this.el
      this.el.dataset.playing = "true"
      if (this.el.dataset.labelStop) this.el.textContent = this.el.dataset.labelStop

      audio.addEventListener("ended", stopCurrentAudio)
      audio.addEventListener("error", stopCurrentAudio)
      audio.play().catch(stopCurrentAudio)
    }

    this.el.addEventListener("click", this._onClick)
  },

  destroyed() {
    this.el.removeEventListener("click", this._onClick)
    if (currentAudioButton === this.el) stopCurrentAudio()
  },
}

export const MnCopyButton = {
  mounted() {
    this._timer = null
    this._onClick = async () => {
      const text =
        this.el.dataset.copyUrl === "true"
          ? window.location.href
          : this.el.dataset.copyText || ""

      if (!text) return

      try {
        await navigator.clipboard.writeText(text)
      } catch {
        // Fallback for non-HTTPS local LAN testing
        const ta = document.createElement("textarea")
        ta.value = text
        ta.style.position = "fixed"
        ta.style.opacity = "0"
        document.body.appendChild(ta)
        ta.select()
        document.execCommand("copy")
        ta.remove()
      }

      this.el.dataset.copied = "true"
      if (this.el.dataset.labelDone) this.el.textContent = this.el.dataset.labelDone
      clearTimeout(this._timer)
      this._timer = setTimeout(() => {
        this.el.dataset.copied = "false"
        if (this.el.dataset.labelIdle) this.el.textContent = this.el.dataset.labelIdle
      }, 1500)
    }

    this.el.addEventListener("click", this._onClick)
  },

  destroyed() {
    clearTimeout(this._timer)
    this.el.removeEventListener("click", this._onClick)
  },
}

export const MnEntryScroll = {
  mounted() {
    const surface = document.getElementById("pub-surface")
    if (!surface) return

    // On mobile the entry sheet takes the full surface, so always start from its left edge.
    if (window.matchMedia("(max-width: 767px)").matches) {
      surface.scrollTo({left: 0, behavior: "auto"})
    } else {
      this.el.scrollIntoView({behavior: "smooth", inline: "nearest", block: "nearest"})
    }
  },
}

export const MnSearchFocus = {
  mounted() {
    this._hadEntry = this.el.dataset.hasEntry === "true"

    this.handleEvent("clear_search_input", () => {
      const input = document.getElementById("pub-search-input")
      if (input instanceof HTMLInputElement) {
        input.value = ""
        input.focus()
      }
    })

    this._onKeydown = (e) => {
      if (e.key !== "/" || e.metaKey || e.ctrlKey || e.altKey) return
      const active = document.activeElement
      if (
        active instanceof HTMLElement &&
        (active.tagName === "INPUT" ||
          active.tagName === "TEXTAREA" ||
          active.isContentEditable)
      ) {
        return
      }
      const input = document.getElementById("pub-search-input")
      if (input instanceof HTMLInputElement) {
        e.preventDefault()
        input.focus()
      }
    }

    window.addEventListener("keydown", this._onKeydown)
  },

  updated() {
    const hasEntry = this.el.dataset.hasEntry === "true"
    // Reset horizontal scroll when returning from an entry sheet back to search/results on mobile.
    if (this._hadEntry && !hasEntry && window.matchMedia("(max-width: 767px)").matches) {
      document.getElementById("pub-surface")?.scrollTo({left: 0, behavior: "auto"})
    }
    this._hadEntry = hasEntry
  },

  destroyed() {
    window.removeEventListener("keydown", this._onKeydown)
  },
}
