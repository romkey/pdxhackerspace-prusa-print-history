import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

// Re-fetches the current page every few seconds and morphs it in place (the page opts in with
// turbo_refreshes_with method: :morph). This is the fallback for the Turbo Stream refresh
// broadcasts: it keeps a wall-mounted dashboard current if the websocket drops, and catches
// changes no poll broadcasts (claims, clears, settings).
export default class extends Controller {
  static values = { interval: { type: Number, default: 30 } }

  connect() {
    this.timer = window.setInterval(() => this.refresh(), this.intervalValue * 1000)
  }

  disconnect() {
    window.clearInterval(this.timer)
  }

  refresh() {
    if (document.hidden || this.busy()) return

    Turbo.visit(window.location.href, { action: 'replace' })
  }

  // Don't yank the page out from under someone typing in a field or using an open menu or dialog.
  busy() {
    const active = document.activeElement
    if (active && active.matches('input, select, textarea, [contenteditable]')) return true

    return document.querySelector('.modal.show, .dropdown-menu.show, details[open]') !== null
  }
}
