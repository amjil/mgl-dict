/**
 * Site-wide focus-delegated integration for `mgl-web-ime`.
 *
 * Any <input> / <textarea> / [contenteditable] marked with `data-mgl-ime`
 * automatically attaches `MglIME` on focus when built-in IME is enabled.
 *
 * Users can toggle between built-in `mgl-web-ime` and native OS IME via:
 *   - Cmd+Shift+M (macOS) / Ctrl+Shift+M (Windows/Linux)
 *   - Clicking `[data-ime-toggle]` in the navigation rail
 */
import {MglIME} from "mgl-web-ime"

const STORAGE_KEY = "mgl:ime:builtin"
const IME_CHROME_SELECTOR = "mgl-candidates, mgl-keyboard, mgl-emoji-picker, [data-ime-toggle]"

let installed = false
let builtinEnabled = true
let activeIme = null
let activeTarget = null
let disconnectObserver = null

function readBaseUrl() {
  return (document.querySelector("meta[name='mgl-ime-url']")?.getAttribute("content") || "").trim()
}

function loadPreference() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY)
    if (raw === "false") return false
    if (raw === "true") return true
  } catch {
    // Ignore storage access failures in private browsing.
  }
  return true
}

function savePreference(value) {
  try {
    localStorage.setItem(STORAGE_KEY, value ? "true" : "false")
  } catch {
    // Ignore storage access failures.
  }
}

function isImeTarget(el) {
  if (!(el instanceof HTMLElement)) return false
  if (!el.matches("[data-mgl-ime]")) return false
  if (el.classList.contains("mn-input-latin")) return false
  return true
}

function destroyActive() {
  if (activeIme) {
    // Keep any in-progress Mongolian preview when leaving the field or clicking Submit.
    activeIme.core?.dismissComposition?.()
    activeIme.destroy()
    activeIme = null
  }
  activeTarget = null
}

function attachTo(el) {
  if (!builtinEnabled || !isImeTarget(el)) {
    destroyActive()
    return
  }

  if (activeTarget === el && activeIme) {
    activeIme.enable()
    if (activeIme.keyboardMode === "virtual") activeIme.showKeyboard()
    return
  }

  destroyActive()
  activeTarget = el
  const baseUrl = readBaseUrl()
  activeIme = new MglIME({
    target: el,
    profile: "auto",
    keyboard: "auto",
    mode: "mongol",
    ...(baseUrl ? {baseUrl} : {}),
    mount: document.body,
  })
}

function syncToggleButtons() {
  const buttons = document.querySelectorAll("[data-ime-toggle]")
  for (const btn of buttons) {
    btn.dataset.imeBuiltin = String(builtinEnabled)
    btn.setAttribute("aria-pressed", String(builtinEnabled))
    const label = builtinEnabled ? btn.dataset.labelBuiltin : btn.dataset.labelSystem
    if (label && btn.textContent !== label) btn.textContent = label
  }
}

export function setBuiltinImeEnabled(next) {
  builtinEnabled = Boolean(next)
  savePreference(builtinEnabled)
  syncToggleButtons()

  if (!builtinEnabled) {
    destroyActive()
    return
  }

  const active = document.activeElement
  if (isImeTarget(active)) attachTo(active)
}

export function toggleBuiltinIme() {
  setBuiltinImeEnabled(!builtinEnabled)
}

export function installGlobalMongolianIme() {
  if (installed) return
  installed = true
  builtinEnabled = loadPreference()

  document.addEventListener("focusin", (e) => {
    const target = e.target
    if (target instanceof Element && target.closest(IME_CHROME_SELECTOR)) return

    if (isImeTarget(target)) {
      attachTo(target)
    } else {
      destroyActive()
    }
  })

  // Click outside inputs and IME popups hides the mobile virtual keyboard cleanly.
  document.addEventListener("pointerdown", (e) => {
    if (!activeIme) return
    const path = e.composedPath ? e.composedPath() : [e.target]
    const insideChrome = path.some(
      (node) =>
        node instanceof Element &&
        (node === activeTarget || node.matches?.(IME_CHROME_SELECTOR))
    )
    if (!insideChrome) destroyActive()
  })

  // Cmd+Shift+M or Ctrl+Shift+M switches between built-in mgl-web-ime and OS IME.
  window.addEventListener(
    "keydown",
    (e) => {
      if ((e.metaKey || e.ctrlKey) && e.shiftKey && e.key.toLowerCase() === "m") {
        e.preventDefault()
        e.stopPropagation()
        toggleBuiltinIme()
      }
    },
    true
  )

  document.addEventListener("click", (e) => {
    const btn = e.target instanceof Element ? e.target.closest("[data-ime-toggle]") : null
    if (!btn) return
    e.preventDefault()
    toggleBuiltinIme()
  })

  window.addEventListener("phx:page-loading-start", (e) => {
    // Keep IME alive during live patches (e.g. search URL sync) while the input stays mounted;
    // disconnectObserver cleans up automatically if the patched DOM removes the input.
    if (e.detail?.kind === "patch") return
    destroyActive()
  })

  // Clean up if LiveView removes the active input node from the DOM.
  disconnectObserver = new MutationObserver(() => {
    if (activeTarget && !activeTarget.isConnected) {
      destroyActive()
    }
  })
  disconnectObserver.observe(document.documentElement, {childList: true, subtree: true})

  syncToggleButtons()
}

export const MglImeToggleHook = {
  mounted() {
    syncToggleButtons()
  },
  updated() {
    syncToggleButtons()
  },
}
