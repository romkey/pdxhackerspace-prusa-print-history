import { Controller } from "@hotwired/stimulus"

// Settings -> Kiosk: keeps a state's sample tile in step with its color pickers, effect and
// intensity slider, so the look can be judged before saving. Mirrors
// KioskTileStyles::Style#css_variables and #css_class.
export default class extends Controller {
  static targets = ["preview", "background", "foreground", "accent", "effect", "intensity", "intensityLabel"]
  static values = { durations: Array }

  update() {
    const intensity = Number(this.intensityTarget.value)
    const effect = this.effectTarget.value
    const style = this.previewTarget.style

    style.setProperty("--tile-bg", this.backgroundTarget.value)
    style.setProperty("--tile-fg", this.foregroundTarget.value)
    style.setProperty("--tile-accent", this.accentTarget.value)
    style.setProperty("--tile-fx-duration", `${this.durationsValue[intensity] || 0}s`)
    style.setProperty("--tile-glow", (1.1 + 0.125 * intensity).toFixed(3))

    this.previewTarget.classList.remove("kiosk-fx--flash", "kiosk-fx--pulse", "kiosk-fx--glow")
    if (intensity > 0) {
      // Restart the animation so a new speed shows at once.
      void this.previewTarget.offsetWidth
      this.previewTarget.classList.add(`kiosk-fx--${effect}`)
    }
    this.intensityLabelTarget.textContent = intensity > 0 ? String(intensity) : "Off"
  }
}
