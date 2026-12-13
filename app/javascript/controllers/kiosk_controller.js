import { Controller } from '@hotwired/stimulus'
import { Turbo } from '@hotwired/turbo-rails'

// Drives /kiosk, a wall-mounted touchscreen. It has to stay correct for weeks with no
// keyboard, through Wi-Fi drops, server restarts and deploys:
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
//   maxAge seconds to shed any memory a long-running browser accumulates. Never while the
//   clear dialog is open.
// - Tapping a tile with a print to clear (data-kiosk-clear-url) loads the clear dialog into the
//   #kiosk_dialog frame. It closes itself after dialogTimeout seconds untouched, and a result
//   screen (data-kiosk-dialog-autoclose) after its own few seconds.
// - While every tile is idle (data-kiosk-idle) and there are screensaver images, it shows the
//   board for `delay` seconds, then one image drifting around the screen for `duration`, then
//   the board for `gap`, and repeats (data-kiosk-screensaver-timing, from Settings -> Kiosk). A
//   touch, an open dialog or a stale board brings the board back and starts the delay over.
export default class extends Controller {
  static targets = ['stream', 'clock', 'date', 'link', 'linkLabel', 'dialog', 'screensaver', 'screensaverImage']
  static values = {
    boardUrl: String,
    version: String,
    timeZone: String,
    resyncInterval: { type: Number, default: 60 },
    staleAfter: { type: Number, default: 180 },
    socketGrace: { type: Number, default: 300 },
    maxAge: { type: Number, default: 12 * 3600 },
    fetchTimeout: { type: Number, default: 15 },
    dialogTimeout: { type: Number, default: 60 }
  }

  connect() {
    this.loadedAt = Date.now()
    this.lastUpdateAt = Date.now()
    this.socketDownSince = null
    this.clockOffset = 0
    this.resyncing = false
    this.idleSince = null
    this.lastTouchAt = Date.now()
    this.saverDismissedAt = 0
    this.saverSkipUntil = 0
    this.lastImageUrl = null
    this.buildFormatters()

    this.onStreamRender = () => this.streamRendered()
    this.onWake = () => this.resync()
    document.addEventListener('turbo:before-stream-render', this.onStreamRender)
    window.addEventListener('online', this.onWake)
    window.addEventListener('focus', this.onWake)
    this.onTouch = () => this.safely(() => this.touched())
    this.onTap = (event) => this.safely(() => this.tapped(event))
    document.addEventListener('pointerdown', this.onTouch, true)
    this.element.addEventListener('click', this.onTap)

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
    document.removeEventListener('pointerdown', this.onTouch, true)
    this.element.removeEventListener('click', this.onTap)
    this.stopDrift()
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
      if (version && this.versionValue && version !== this.versionValue && !this.dialogOpen()) {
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
    if ((socketStuck || tooOld) && !this.dialogOpen()) await this.reloadIfReachable()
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
    this.updateDialog()
    this.updateScreensaver()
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

  // --- touch and the clear dialog ---------------------------------------------------------

  touched() {
    this.lastTouchAt = Date.now()
    if (this.screensaverShowing()) {
      this.saverDismissedAt = Date.now()
      this.hideScreensaver()
    }
  }

  tapped(event) {
    // The tap that woke the board from the screensaver isn't meant for a tile.
    if (Date.now() - this.saverDismissedAt < 750 || this.dialogOpen()) return

    const tile = event.target.closest('[data-kiosk-clear-url]')
    if (tile) this.openDialog(tile.dataset.kioskClearUrl)
  }

  openDialog(url) {
    if (!this.hasDialogTarget) return

    this.hideScreensaver()
    this.dialogTarget.src = url
  }

  closeDialog() {
    if (!this.hasDialogTarget) return

    this.dialogTarget.removeAttribute('src')
    this.dialogTarget.innerHTML = ''
    this.autoclose = null
  }

  // A tap on the dimmed backdrop, outside the dialog box, closes it.
  dismissDialog(event) {
    if (event.target === event.currentTarget) this.closeDialog()
  }

  dialogOpen() {
    return this.hasDialogTarget && (this.dialogTarget.hasAttribute('src') || this.dialogTarget.childElementCount > 0)
  }

  updateDialog() {
    if (!this.dialogOpen()) return

    const result = this.dialogTarget.querySelector('[data-kiosk-dialog-autoclose]')
    if (result) {
      if (this.autoclose?.element !== result) {
        this.autoclose = { element: result, at: Date.now() + Number(result.dataset.kioskDialogAutoclose) * 1000 }
      }
      if (Date.now() >= this.autoclose.at) this.closeDialog()
      return
    }

    // Walked away mid-choice: put the board back.
    if (Date.now() - this.lastTouchAt > this.dialogTimeoutValue * 1000) this.closeDialog()
  }

  // --- screensaver ---------------------------------------------------------------------------

  screensaverImages() {
    const board = this.element.querySelector('#kiosk_board')
    try {
      return JSON.parse(board?.dataset.kioskScreensaverImages || '[]')
    } catch (_error) {
      return []
    }
  }

  // Seconds; see KioskSettings#screensaver_timing. Rides on #kiosk_board, so a change
  // arrives with the next resync.
  screensaverTiming() {
    const fallback = { delay: 60, duration: 60, gap: 60 }
    const board = this.element.querySelector('#kiosk_board')
    try {
      const timing = { ...fallback, ...JSON.parse(board?.dataset.kioskScreensaverTiming || '{}') }
      return Object.values(timing).every((seconds) => Number(seconds) > 0) ? timing : fallback
    } catch (_error) {
      return fallback
    }
  }

  // Whether the screensaver should be up, `elapsed` ms after the board went idle or was touched.
  screensaverDue(elapsed) {
    const { delay, duration, gap } = this.screensaverTiming()
    if (elapsed < delay * 1000) return false

    return this.screensaverRunLeft(elapsed) > 0
  }

  // Milliseconds left in the screensaver run that `elapsed` falls in; 0 or less between runs.
  screensaverRunLeft(elapsed) {
    const { delay, duration, gap } = this.screensaverTiming()
    if (elapsed < delay * 1000) return 0

    return duration * 1000 - (elapsed - delay * 1000) % ((duration + gap) * 1000)
  }

  allIdle() {
    const tiles = this.element.querySelectorAll('.kiosk-tile')
    return tiles.length > 0 && Array.from(tiles).every((tile) => tile.dataset.kioskIdle === 'true')
  }

  updateScreensaver() {
    if (!this.hasScreensaverTarget) return

    const now = Date.now()
    const images = this.screensaverImages()
    const stale = this.element.classList.contains('kiosk--stale')
    if (!this.allIdle() || images.length === 0 || stale || this.dialogOpen()) {
      this.idleSince = null
      this.hideScreensaver()
      return
    }

    if (this.idleSince === null) this.idleSince = now
    // Counted from going idle, or from the last touch.
    const since = Math.max(this.idleSince, this.lastTouchAt)
    if (this.screensaverDue(now - since) && now >= this.saverSkipUntil) {
      this.showScreensaver(images)
    } else {
      this.hideScreensaver()
    }
  }

  screensaverShowing() {
    return this.hasScreensaverTarget && !this.screensaverTarget.hidden
  }

  showScreensaver(images) {
    if (this.screensaverShowing()) return

    const choices = images.length > 1 ? images.filter((url) => url !== this.lastImageUrl) : images
    const url = choices[Math.floor(Math.random() * choices.length)]
    this.lastImageUrl = url

    const image = this.screensaverImageTarget
    image.onload = () => this.safely(() => this.startDrift())
    image.onerror = () => this.safely(() => {
      // A missing image would leave a black screen: show the board for the rest of this run.
      const since = Math.max(this.idleSince ?? Date.now(), this.lastTouchAt)
      this.saverSkipUntil = Date.now() + Math.max(this.screensaverRunLeft(Date.now() - since), 0)
      this.hideScreensaver()
    })
    image.style.visibility = 'hidden'
    this.screensaverTarget.hidden = false
    // Reassigning the src a picture already has may fire no load event, so start it here.
    if (image.getAttribute('src') === url && image.complete && image.naturalWidth > 0) {
      this.startDrift()
    } else {
      image.src = url
    }
  }

  hideScreensaver() {
    if (!this.screensaverShowing()) return

    this.stopDrift()
    // A load or error still on its way belongs to a run that is over.
    this.screensaverImageTarget.onload = null
    this.screensaverImageTarget.onerror = null
    this.screensaverTarget.hidden = true
  }

  // Drift one image around the screen, bouncing off the edges.
  startDrift() {
    this.stopDrift()
    const image = this.screensaverImageTarget
    const bounds = () => ({
      x: Math.max(0, window.innerWidth - image.offsetWidth),
      y: Math.max(0, window.innerHeight - image.offsetHeight)
    })
    const start = bounds()
    // Crosses the screen in about twelve seconds, at a random angle.
    const speed = Math.hypot(window.innerWidth, window.innerHeight) / 12
    const angle = Math.PI / 8 + Math.random() * Math.PI / 4 + Math.floor(Math.random() * 4) * Math.PI / 2
    this.drift = { x: Math.random() * start.x, y: Math.random() * start.y, dx: speed * Math.cos(angle), dy: speed * Math.sin(angle), at: null }
    image.style.visibility = 'visible'

    const step = (time) => {
      const drift = this.drift
      if (!drift) return

      const seconds = drift.at === null ? 0 : Math.min((time - drift.at) / 1000, 0.1)
      drift.at = time
      const limit = bounds()
      drift.x += drift.dx * seconds
      drift.y += drift.dy * seconds
      if (drift.x <= 0 || drift.x >= limit.x) { drift.dx = drift.x <= 0 ? Math.abs(drift.dx) : -Math.abs(drift.dx) }
      if (drift.y <= 0 || drift.y >= limit.y) { drift.dy = drift.y <= 0 ? Math.abs(drift.dy) : -Math.abs(drift.dy) }
      drift.x = Math.min(Math.max(drift.x, 0), limit.x)
      drift.y = Math.min(Math.max(drift.y, 0), limit.y)
      image.style.transform = `translate(${drift.x}px, ${drift.y}px)`
      this.driftFrame = window.requestAnimationFrame(step)
    }
    this.driftFrame = window.requestAnimationFrame(step)
  }

  stopDrift() {
    if (this.driftFrame) window.cancelAnimationFrame(this.driftFrame)
    this.driftFrame = null
    this.drift = null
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
