/**
 * Progressive enhancement for native <select> in vertical-lr forms.
 * Runtime lives in mgl-common-ui (`enhanceSelect`).
 *
 * Hook this on a `.mn-select-host` wrapper with `phx-update="ignore"` so
 * LiveView does not strip the injected trigger/list.
 * Uses `portal: true` so listboxes are never clipped by card containers.
 */
import {enhanceSelect} from "mgl-common-ui"

export const MnSelect = {
  mounted() {
    this._select = this.el.matches("select") ? this.el : this.el.querySelector("select")
    if (!(this._select instanceof HTMLSelectElement)) return
    this._syncExternalValue()
    this._api = enhanceSelect(this._select, {portal: true})
  },

  updated() {
    this._syncExternalValue()
    this._api?.sync()
  },

  destroyed() {
    this._api?.destroy()
    this._api = null
    this._select = null
  },

  _syncExternalValue() {
    if (!this._select) return
    const nextValue = this.el.dataset.value
    if (nextValue !== undefined && this._select.value !== nextValue) {
      this._select.value = nextValue
    }
  },
}
