/**
 * Wheel mapping for vertical-lr surfaces.
 * Runtime lives in mgl-common-ui; this hook keeps LiveView markup
 * with phx-hook="MongolianScroll" from erroring.
 */
import {install} from "mgl-common-ui"

const SCROLL_CONTAINERS = [".mn-surface"].join(", ")

/**
 * Register the site-wide wheel interceptor once.
 */
export function installGlobalMongolianWheelScroll() {
  install({
    selector: SCROLL_CONTAINERS,
    keyboard: true,
    drag: true,
  })
}

export const MongolianScroll = {
  mounted() {},
}
