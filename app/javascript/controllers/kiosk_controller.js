import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

// Drives /kiosk, a wall display nobody will ever touch. It has to stay correct for weeks with
// no keyboard, through Wi-Fi drops, server restarts and deploys:
//
// - Tiles arrive over the Turbo Stream websocket (Action Cable reconnects on its own, forever).
// - Every resyncInterval seconds, and right after the socket comes back, it re-fetches the whole
//   board, so anything missed while disconnected (or a printer added or removed) catches up.
// - The clock and countdowns tick locally, corrected for the Pi's clock drift by the server
//   time stamped on each tile.
// - If nothing has updated for staleAfter seconds the board fades and the bar says so, rather
//   than showing a frozen countdown as if it were live.
// - It reloads the page only after the server has just answered (so a reload can't land on a
//   browser error page with no script left to recover): when a deploy changes the version, when
//   the socket stays down while plain HTTP works (e.g. a rejected subscription), and every
//   maxAge seconds to shed any memory a long-running browser accumulates.
export default class extends Controller {
  static targets = ['stream', 'clock', 'date', 'link', 'linkLabel']
  static values = {
    boardUrl: String,
    version: String,
    timeZone: String,
    resyncInterval: { type: Number, default: 60 },
    staleAfter: { type: Number, default: 180 },
    socketGrace: { type: Number, default: 300 },
    maxAge: { type: Number, default: 12 * 3600 },
    fetchTimeout: { type: Number, default: 15 }
  }

  connect() {
    this.loadedAt = Date.now()
    this.lastUpdateAt = Date.now()
    this.socketDownSince = null
    this.clockOffset = 0
    this.resyncing = false
    this.buildFormatters()

    this.onStreamRender = () => this.streamRendered()
    this.onWake = () => this.resync()
    document.addEventListener('turbo:before-stream-render', this.onStreamRender)
    window.addEventListener('online', this.onWake)
    window.addEventListener('focus', this.onWake)

    this.observeStream()
    this.tick()
    this.tickTimer = window.setInterval(() => this.safely(() => this.tick()), 1000)
    this.resyncTimer = window.setInterval(() => this.resync(), this.resyncIntervalValue * 1000)
  }

  disconnect() {
    window.clearInterval(this.tickTimer)
    window.clearInterval(this.resyncTimer)
    this.streamObserver?.disconnect()
    document.removeEventListener('turbo:before-stream-render', this.onStreamRender)
    window.removeEventListener('online', this.onWake)
    window.removeEventListener('focus', this.onWake)
  }

  // --- websocket -------------------------------------------------------------------------

  observeStream() {
    if (!this.hasStreamTarget) return

    this.streamObserver = new MutationObserver(() => this.safely(() => this.streamStateChanged()))
    this.streamObserver.observe(this.streamTarget, { attributes: true, attributeFilter: ['connected'] })
    if (!this.streamConnected()) this.socketDownSince = Date.now()
  }

  streamConnected() {
    return this.hasStreamTarget && this.streamTarget.hasAttribute('connected')
  }

  streamStateChanged() {
    if (this.streamConnected()) {
      const wasDown = this.socketDownSince !== null
      this.socketDownSince = null
      // Broadcasts sent while we were away are gone; fetch the current board.
      if (wasDown) this.resync()
    } else if (this.socketDownSince === null) {
      this.socketDownSince = Date.now()
    }
    this.updateLinkState()
  }

  streamRendered() {
    this.lastUpdateAt = Date.now()
    // The stream action applies after this event; read the new tiles once it has.
    window.setTimeout(() => this.safely(() => this.tick()), 0)
  }

  // --- periodic resync ---------------------------------------------------------------------

  async resync() {
    if (this.resyncing) return
    this.resyncing = true
    try {
      const response = await this.fetchWithTimeout(this.boardUrlValue, {
        headers: { Accept: 'text/vnd.turbo-stream.html' }
      })
      if (!this.usableResponse(response, 'turbo-stream')) return

      const html = await response.text()
      const version = response.headers.get('X-App-Version')
      if (version && this.versionValue && version !== this.versionValue) {
        await this.reloadIfReachable()
        return
      }

      Turbo.renderStreamMessage(html)
      this.lastUpdateAt = Date.now()
      window.setTimeout(() => this.safely(() => this.tick()), 0)
      await this.maybeRecycle()
    } catch (_error) {
      // Offline or timed out: keep showing what we have; the next tick marks it stale.
    } finally {
      this.resyncing = false
    }
  }

  // HTTP works, so a reload is safe. Do it when the socket has been down too long (a
  // subscription the server rejected never comes back by itself) or the page is old.
  async maybeRecycle() {
    const age = Date.now() - this.loadedAt
    // The age floor keeps a socket that never connects at all (a proxy without websocket
    // support) from reloading every few minutes; the resync keeps the board current anyway.
    const socketStuck = this.socketDownSince !== null && age > 30 * 60 * 1000 &&
      Date.now() - this.socketDownSince > this.socketGraceValue * 1000
    const tooOld = age > this.maxAgeValue * 1000
    if (socketStuck || tooOld) await this.reloadIfReachable()
  }

  async reloadIfReachable() {
    try {
      const response = await this.fetchWithTimeout(window.location.href, { headers: { Accept: 'text/html' } })
      if (this.usableResponse(response, 'text/html')) window.location.reload()
    } catch (_error) {
      // Not reachable after all; try again on a later resync.
    }
  }

  usableResponse(response, contentType) {
    // A redirect means the session or network check sent us to the login page.
    return response.ok && !response.redirected &&
      (response.headers.get('Content-Type') || '').includes(contentType)
  }

  async fetchWithTimeout(url, options = {}) {
    const controller = new AbortController()
    const timer = window.setTimeout(() => controller.abort(), this.fetchTimeoutValue * 1000)
    try {
      return await fetch(url, { ...options, cache: 'no-store', credentials: 'same-origin', signal: controller.signal })
    } finally {
      window.clearTimeout(timer)
    }
  }

  // --- clock, countdowns, staleness -----------------------------------------------------

  tick() {
    this.readServerTime()
    const now = new Date(Date.now() + this.clockOffset)
    if (this.hasClockTarget) this.clockTarget.textContent = this.clockFormat.format(now)
    if (this.hasDateTarget) this.dateTarget.textContent = this.dateFormat.format(now)

    this.element.querySelectorAll('[data-kiosk-finish-at]').forEach((element) => {
      const seconds = Math.max(0, Math.round((Number(element.dataset.kioskFinishAt) - now.getTime()) / 1000))
      const text = this.formatTimeLeft(seconds)
      if (element.textContent !== text) element.textContent = text
    })

    this.updateLinkState()
  }

  // Each freshly rendered tile carries the server's time; use it to correct the local clock.
  readServerTime() {
    this.element.querySelectorAll('[data-kiosk-server-now]').forEach((element) => {
      const serverNow = Number(element.dataset.kioskServerNow)
      if (serverNow > 0) this.clockOffset = serverNow - Date.now()
      element.removeAttribute('data-kiosk-server-now')
    })
  }

  updateLinkState() {
    const stale = Date.now() - this.lastUpdateAt > this.staleAfterValue * 1000
    let state = 'live'
    let label = 'Live'
    if (stale) {
      state = 'stale'
      label = `No updates since ${this.clockFormat.format(new Date(this.lastUpdateAt + this.clockOffset))}`
    } else if (!this.streamConnected()) {
      state = 'reconnecting'
      label = 'Reconnecting…'
    }

    this.element.classList.toggle('kiosk--stale', stale)
    if (this.hasLinkTarget && this.linkTarget.dataset.state !== state) this.linkTarget.dataset.state = state
    if (this.hasLinkLabelTarget && this.linkLabelTarget.textContent !== label) {
      this.linkLabelTarget.textContent = label
    }
  }

  // Mirrors KioskHelper#kiosk_time_left.
  formatTimeLeft(seconds) {
    if (seconds < 60) return '<1m'

    const totalMinutes = Math.floor(seconds / 60)
    const hours = Math.floor(totalMinutes / 60)
    const minutes = totalMinutes % 60
    if (hours === 0) return `${minutes}m`

    return `${hours}h ${String(minutes).padStart(2, '0')}m`
  }

  buildFormatters() {
    const timeZone = this.timeZoneValue || undefined
    try {
      this.clockFormat = new Intl.DateTimeFormat('en-GB', {
        hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false, timeZone
      })
      this.dateFormat = new Intl.DateTimeFormat('en-US', { weekday: 'long', month: 'short', day: 'numeric', timeZone })
    } catch (_error) {
      // Unknown zone name in this browser: fall back to the Pi's own zone.
      this.clockFormat = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false })
      this.dateFormat = new Intl.DateTimeFormat('en-US', { weekday: 'long', month: 'short', day: 'numeric' })
    }
  }

  // One bad tick must never stop the timers.
  safely(callback) {
    try {
      callback()
    } catch (error) {
      console.error('kiosk:', error)
    }
  }
}
