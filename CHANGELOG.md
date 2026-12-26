# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed

- The `syslog` container in `docker-compose.server.yml` now has its own IP and MAC address on the printers' network
  instead of using a port on the server, so it can run beside another syslog server. **Before upgrading**, set
  `SYSLOG_PARENT_INTERFACE`, `SYSLOG_SUBNET`, `SYSLOG_GATEWAY`, `SYSLOG_IP_ADDRESS` and `SYSLOG_MAC_ADDRESS` in the
  env file, and point the printers' syslog host at the new address. Needs Docker Engine 28 or later. See the README.

### Fixed

- `docker-compose.server.yml` now defaults to the image releases are published to,
  `ghcr.io/romkey/pdxhackerspace-prusa-print-history`. Servers that don't set `IMAGE` were pointed at a different name.

## [0.33.0] - 2026-12-22

### Added

- Stuck filament detection stays on. After every print, and once an hour while a printer isn't busy, the app asks
  each Prusa printer whether stuck filament detection is on. If it's off, the app turns it back on and adds an
  automatic entry to the printer's service log. The printer page shows the last answer. This needs the new `syslog`
  container, syslog turned on at the printer, and Prusa Connect set up; see the README.
- Admins can check stuck filament detection by hand on a printer's page, through Prusa Connect or PrusaLink. The
  PrusaLink check runs as a tiny print, so it asks for confirmation first.
- **Printer logs**, a new page for admins. Everything the printers send over syslog is stored with the printer it came
  from, and known messages are explained in plain language. Filter by printer or to problems only, and search. Logs
  are kept for 30 days; change that under **Settings → Data retention**.

### Fixed

- Two background tasks renewing the Prusa Connect login at the same moment could invalidate it, so an admin had to
  paste a new refresh token.
- Camera photos reach Prusa Connect again. Prusa retired the address the app was uploading to, so every upload was
  failing.
- Photos more than five minutes old are no longer sent to Prusa Connect, so after an outage it doesn't show an old
  picture as the current one.

## [0.32.0] - 2026-12-21

### Added

- Camera offline detection. When a printer's camera hasn't sent a photo for three minutes, its last photo is
  replaced by a gray **Camera offline** box on the dashboard, the printer page and the job list, so an old picture
  of the bed is no longer passed off as the live view. Change the time under **Settings → Dashboard and footer**.
- A camera that stays offline that long gets an automatic **Camera not responding** problem in the printer's service
  log. The problem is resolved on its own when the camera starts sending photos again.

### Fixed

- Print notifications (email and Slack) no longer attach a photo taken long before the print ended or needed
  attention. A photo is only attached if the camera was still working at that point.
- A printer's page no longer shows the camera photo of a private print to people other than its owner and admins.
- Service log entries the app writes itself, such as firmware readings, now show **Automatic** as the author instead
  of **Shop visitor**.

## [0.31.0] - 2026-12-13

### Added

- Screensaver timing. Under **Settings → Kiosk**, set how many idle minutes pass before the first screensaver, how
  long each screensaver runs, and how long the board shows between screensavers. Each defaults to one minute, as
  before.
- A screensaver status line on **Settings → Kiosk** says whether the screensaver would run right now, and if not,
  why: no images, all images paused, or which printers are keeping the board up and what they're doing.
- Pause a screensaver image without deleting it: untick **Use** under it on **Settings → Kiosk**. New uploads start in
  use.
- Clearing instructions. Under **Settings → Kiosk**, write a message saying where a cleared print goes or how to take
  it off the bed. It appears in the kiosk's clear dialog and above the clear buttons on a print's page.

### Fixed

- The kiosk screensaver now runs when a printer is offline or out of service with a print still on its bed. Those
  printers count as idle; only an available printer with a print waiting to be cleared keeps the board up.

## [0.30.0] - 2026-12-13

### Added

- Choose how each kiosk tile state looks. **Settings → Kiosk → Tile colors and effects** lists every state (available,
  printing, paused, needs attention, error, waiting for a claim, print done, unclaimed print done, offline, out of
  service) with pickers for the background, text and accent colors, an effect (flash, pulse border or glow) and an
  intensity slider, where 0 means no effect. Each row previews the result as you change it. The defaults are the
  kiosk's current look, and **Reset to defaults** restores it.

## [0.29.0] - 2026-12-13

### Added

- Clear prints from the kiosk touchscreen. Tap a printer whose print is done to open a dialog naming the printer:
  **Clear to *location*** clears it and prints a receipt, and Spaghetti, Printer jammed, Filament issue and Blobbed
  clear it as failed. Set the location under the new **Settings → Kiosk** page.
- A kiosk screensaver. When every printer is idle, the kiosk alternates a minute of the board with a minute of one
  picture drifting around the screen. Upload the pictures under **Settings → Kiosk**; a touch brings the board back.
- Kiosk tiles show a finished print that is still on the bed in teal, and an unclaimed one pulses gently.

### Changed

- On the kiosk, out-of-service printers are now black with white text instead of yellow, and a print that needs
  attention flashes hard between orange and white.

## [0.28.0] - 2026-12-11

### Added

- Filament types can require training. A new **Training required** column on the Filament types page shows it,
  and each type's edit page lets you pick the topics. While claims are enforced, a member needs those topics, on
  top of the printer's, to claim a print that uses that filament.
- Allow or ban specific filament types on a single printer, overriding the automatic list from its hardened nozzle
  and ventilation. Use **Customize** next to a printer on the Filament types page, or the link on the printer's
  edit page. A print using a banned filament is paused like any other disallowed filament.
- **Settings → Training** shows every training topic with the printers and filament types that require it, and
  flags topics that are required somewhere but missing from the list.

### Changed

- Settings is now split into pages with a side nav instead of one long page: Dashboard and footer, Data retention,
  Training, Claim enforcement, Sign-in links and kiosks, Printers, Filament types, Label printers, API and tokens,
  Prusa Connect, and Home Assistant. Filament types, sign-in links and kiosks, and training each have their own
  page instead of being tucked inside other sections. The filament enforcement switch is now on the Filament types
  page.

## [0.27.1] - 2026-12-05

### Fixed

- Claiming a print that was paused for a claim now keeps trying to continue it until the printer is printing again.
  Before, a single failed try left the print paused for good. That happened most often on Bambu printers, which can
  take a while to finish pausing and refuse to resume until they have. The app now asks again every minute or two,
  up to five times. If the printer still won't continue, the print's timeline says "Claimed, but the printer didn't
  continue" and why, so you know to resume it at the printer.

## [0.27.0] - 2026-12-05

### Changed

- Each condition on the `/kiosk` board now has its own color: green when available, white while printing, blue
  when paused, orange when it needs attention, red on an error, magenta when it's waiting for a claim, yellow
  when out of service, and gray when offline. An out-of-service printer shows the reason it was taken out.
- Kiosk tiles flag prints nobody has claimed. On a printer that enforces claims, an unclaimed print gets a
  flashing magenta border, and a print paused for a claim turns magenta and says "Claim me".
- Kiosk tiles note, in small print, whether a printer is ventilated or has a hardened or high-flow nozzle.

## [0.26.1] - 2026-12-04

### Fixed

- Live updates now work however you reach the app. The kiosk showed "Reconnecting…" forever, and the dashboard
  quietly fell back to refreshing every 30 seconds, when the browser reached the app at an address other than
  `APP_HOST` (such as an internal hostname or IP) or over https while `APP_PROTOCOL` was `http`.

## [0.26.0] - 2026-12-04

### Added

- A wall-display board at `/kiosk`, for a monitor on the shop network (sized for a 1080p screen). It shows the
  time and every printer in two columns, with no scrolling for up to ten printers. Each printer's tile is
  colored by state: green when it's available, white while it's printing, amber when it's paused or needs
  attention, red on an error, and gray when it's offline or out of service. A printing printer shows the time
  left in large type that counts down live, plus the file and filament; an idle one shows its filament and
  nozzle size. The board updates itself as printers are polled and recovers on its own from network drops,
  server restarts, and new releases. If it can't get updates for a few minutes it fades out and says so, rather
  than showing old times as if they were current. Private prints never show their filename there.

## [0.25.7] - 2026-11-30

### Fixed

- The dashboard now updates itself; you no longer have to reload it. It refreshes whenever a printer is polled and, as a fallback, every 30
  seconds, keeping your filters and scroll position. It holds off while you're typing in a field or have a menu
  or dialog open, and while the tab is in the background.

## [0.25.6] - 2026-12-01

### Fixed

- Claiming a print in the few seconds after it started, before the app had paused it, no longer leaves it paused
  anyway. The app now checks for a claim right before pausing, and if the claim lands while the pause is on its
  way, it continues the print straight away.
- An unclaimed print is now paused sooner after it starts. The app no longer waits for the print's thumbnail to
  download before pausing it.

## [0.25.5] - 2026-11-30

### Changed

- A job's print timeline now shows a claim hold as its own striped stretch ("Paused waiting for a claim"), from the
  moment the app paused the print until a claim continued it, with its own markers for the pause (W), the
  claim continuing it (K) and a cancel because nobody claimed it (U). Filament holds get a red striped stretch
  and an M marker.
- The Events list on the job page, the printer page and the Events page now spell these out in plain words:
  "Paused: waiting for a claim", "Claimed: print continued", "Cancelled: nobody claimed it", "Paused: filament
  not allowed on this printer" and "Continued at the printer despite the filament hold". Each has a colored
  edge and its full explanation.
- Claiming a held print now adds a "Claimed: print continued" event, so the timeline shows where the claim
  restarted it.

## [0.25.4] - 2026-11-29

### Fixed
- **Claim this print** in the "Paused: waiting for a claim" banner now opens the claim dialog and claims the print. Before, it only opened the print's page. Signed-out visitors get **Sign in to claim** instead.
- Claiming a print that is stopped on a printer that enforces claims now always continues it. Before, the claim was saved but the print stayed paused if the app had lost track of having paused it.

## [0.25.3] - 2026-11-29

### Fixed
- Claiming a print the app paused for a claim now continues it even when the print had lost its hold marker, as could happen with Bambu printers. Previously the claim was recorded but the print stayed paused. The app now logs "[ClaimEnforcement] sent resume for claimed job" when it sends the resume.

## [0.25.2] - 2026-11-29

### Changed
- A print stopped waiting for a claim is now flagged at the top of its dashboard card: an amber band across the camera photo reads "Paused: waiting for a claim", and the card gets a thick amber outline. The printer's status reads "paused · waiting for a claim" (or "attention · waiting for a claim") on the dashboard, the printer list, and the printer page.

### Fixed
- The "Paused: waiting for a claim" banner now shows for any stopped, unclaimed print on a printer that enforces claims, including Bambu prints that report a pause as needing attention. Previously it could be missing even though the app kept re-pausing the print.

## [0.25.1] - 2026-11-28

### Fixed
- Claiming a print that was paused for a claim on a Bambu printer now continues it. The printer often reports such a pause as needing attention, and the app refused to resume it from that state. Admins' **Resume** button on Bambu printers works in that state too.

## [0.25.0] - 2026-11-28

### Added
- **Settings → Claims → Pauses before cancelling** (default 3). An unclaimed print that keeps being continued without a claim is paused again up to this many times; continued once more, it is cancelled. The claim webhook gets a `print_cancelled` notice when that happens.

### Changed
- A print paused for a claim now shows a large "Paused: waiting for a claim" notice with a **Claim this print** button on the dashboard and its printer's page, and how many pauses it has used. On its last pause the notice turns red and warns that continuing it again without a claim will cancel it.

### Fixed
- While claims are enforced, an unclaimed print can no longer be kept running by resuming it from the printer or a slicer: the app pauses it again within a minute or two until someone claims it. A print that was already running unclaimed when enforcement was turned on for its printer is paused too. Resuming a print held only for its filament still lets it carry on.

## [0.24.0] - 2026-11-25

### Added
- Each printer's edit page has **Enforce claims** and **Enforce filament types** checkboxes, on by default. The settings of the same name still turn each feature on or off everywhere; while one is on, it applies only to printers that have it checked.
- The dashboard and each printer's page show "Claim required" and "Filament checked" on the printers where those apply. The printer page also says when a printer is exempted.
- The API's printer object has `enforces_claims` and `enforces_filament_types`.
- Filament types can be marked **common**. PLA, PETG, ABS, ASA and TPU start out common. On Settings → Filament types, click a type's star to change it, or use the checkbox on its edit page. Common types are listed first everywhere.

### Changed
- Dashboard printer cards show pills only for common filament types. The others are in a "+N more" menu next to them. The printer page still lists every type.
- The camera photos and print previews on the dashboard now line up across each row, however much each printer's name, training and filament list takes up.

## [0.23.0] - 2026-11-25

### Added
- More filament types, covering what Prusa and Bambu sell: PVB, BVOH, PP, PP-GF, PP-CF, PA-GF, PET-CF, PPA-CF, PPS-CF, PC-CF, ABS-GF, ASA-CF, ASA-Aero, PETG-ESD and PEI. Existing installs get them automatically; types you've already added by the same name are left alone.
- The names Bambu printers report for TPU for AMS, PLA Aero, PC FR and the Bambu support filaments (PLA-S, PA-S, ABS-S) now match TPU, PLA, PC, PLA, PA and ABS.

### Changed
- TPU now needs ventilation, so it's only allowed on printers marked as having ventilation. Existing installs are updated automatically.
- PET-CF is its own type (it needs a hardened nozzle and ventilation) instead of another name for PETG-CF.

## [0.22.0] - 2026-11-25

### Added
- Training topics. Admins list them under Settings → Claims (they match the names in Authentik's training list) and choose on each printer's edit page which ones it requires, or none. While Enforce claims is on, a member needs every topic a printer requires to claim prints on it. Every printer, Bambu included, starts out requiring Prusa, matching how Enforce claims worked before, so nothing changes until you edit them.
- Every printer on the dashboard and on its own page is labeled with the training it requires, or "No training required".
- The Users page shows each member's training topics instead of just Prusa yes/no.
- The API's printer object has a `required_training` list.

## [0.21.0] - 2026-11-25

### Added
- Filament types, under Settings → Filament types. The list starts with PLA, PETG, ABS, ASA, TPU, PC, PA (nylon), PA-CF, PLA-CF, PETG-CF, PVA and HIPS. Each has nozzle and bed temperature ranges, other names it goes by, and whether it needs a hardened nozzle or ventilation. Admins can add, edit and remove types.
- Each printer's edit page says whether it has a hardened nozzle and ventilation. The dashboard shows pills under each printer for the filament types it may print, and the printer page shows them at the top.
- An **Enforce filament types** setting (off by default). When it's on, a print whose filament its printer may not run (say ABS on a printer without ventilation) is paused when it starts. The dashboard and the printer page flag it and say why. Resume it on the printer once it's sorted out.
- Prints paused because nobody has claimed them are now flagged on the dashboard and printer page too.

### Changed
- The claim-enforcement webhook also fires when a print is paused for its filament. Its JSON has a new `reasons` list and a `job.filament_problem` field.

### Fixed
- Small status badges such as "Out of service", "Open", "Admin", "Default" and an API token's "Paused", "Expired" or "Revoked" were nearly invisible. They now show a soft colored background in both light and dark mode.

## [0.20.0] - 2026-11-25

### Added
- API tokens. Open your name in the top right and choose API tokens to create one, then use it with the new JSON API (`/api/v1`). Each token is read only, read and write, or read, write and delete, can be limited to certain network addresses, and can be paused, renewed, rotated or revoked. Admins see and manage everyone's tokens and can create tokens for any member.
- An API and tokens section in Settings: turn the API on (it starts off), let members create their own tokens or not, cap what member tokens can do, set default and maximum token lifetimes separately for members and admins, choose how long an expired token can still be renewed, require tokens to come from the shop network, and require owners to have signed in recently for their tokens to keep working.
- API endpoints to list printers and prints, claim and release prints, clear a print (successful, or failed with a reason) and undo a clear, and report a problem with a printer. Every print in a response says which of those actions the caller may take.
- Sign-in links: through the API a member can have a single-use sign-in link emailed to them, or a link that opens the problem report form for a printer. Opening the link asks them to confirm before signing in. Admins can turn links off, allow them for admins (off by default), and set how long they last (one hour by default).
- Keyfob kiosks: an admin can create a kiosk device token. When a member scans in, the kiosk exchanges the member's Authentik member ID for a two-minute session that can list printers, claim, release, clear, report a problem, and request sign-in links, with member powers only, even for admins. An admin can allow a kiosk to show sign-in and problem-report links as QR codes, which expire after five minutes by default.
- The app reads a new `member_id` claim from Authentik at sign-in and shows it on the Users page. Kiosks use it to identify members.
- An API reference at `/api/v1/docs`, written for both people and AI agents.
- An **Enforce claims** setting (off by default). When it's on, only members trained on the printers (and admins) can claim prints, and a print that nobody has claimed when it starts is paused automatically. As soon as someone claims it, the print continues. An optional webhook URL gets a JSON notice (`print_paused` or `print_continued`) each time this happens.

### Changed
- Any signed-in member can now clear a print, from anywhere. Before, clearing needed an admin or a computer on the shop network.
- A print that someone has already claimed can no longer be claimed by another member. Admins can still take over a claim.
- Undoing a clear now needs a signed-in member, and a new setting decides whether members can do it or only admins. Visitors on the shop network who are not signed in can still clear prints, but can no longer undo a clear.

## [0.19.0] - 2026-11-23

### Added
- Printer firmware versions are read hourly (from PrusaLink, Bambu LAN, or Prusa Connect as a fallback). Bambu printers also track each AMS and toolhead module. The first reading and every later change are logged as repairs in the printer's service log, and the current version is shown on the printer page.
- The Jobs page's history download is now a menu with CSV and JSON options.
- Problems and repairs can be kept from lowering a printer's reliability score, for issues that weren't the printer's fault (like a printer left unplugged from the network after a move). Choose "Resolve, don't count against reliability" when resolving a problem, tick "Don't count against reliability" when logging a repair, or switch any past problem or repair either way from the service log.

## [0.18.0] - 2026-11-22

### Added
- Download your print history as a CSV from the Jobs page. The file includes only your own prints and respects the status, printer and date filters you have applied.

## [0.17.1] - 2026-11-19

### Security
- Docker images run Ruby 4.0.10, matching the app, so the published regular-expression and string case-conversion fixes are in the image you deploy.
- The stylesheet watcher's file matcher is updated past a published denial-of-service issue.

### Changed
- Docker images use Node.js 26.13.1. Yarn is installed with npm because current Node no longer includes Corepack. Ruby gems and front-end packages are refreshed, including Bundler 4.1.0.

## [0.17.0] - 2026-11-17

### Added
- A Prometheus `/metrics` endpoint, protected by a bearer token (`METRICS_TOKEN`) and off
  until you set one. It reports users, printers and their state and reliability, jobs by
  status and printer, failure reasons, print time, filament, job durations, the service log,
  Home Assistant health, and Sidekiq queues.

## [0.16.0] - 2026-11-16

### Added
- Printer reports sort when you click a column heading. Click the heading again to reverse the order.
- A service log for problems and repairs. Anyone on the shop network can report
  a problem. Signed-in users can log a repair, resolve a problem, and mark a
  printer out of service.
- Each printer has a reliability score for the last 90 days. Attentions count
  only while the printer is in service. The dashboard links to a printer's
  service log and shows when a printer is out of service. Print jobs can't be
  sent to a printer that is out of service.

## [0.15.9] - 2026-11-12

### Security
- Updated rubyzip to 3.x, which fixes a published vulnerability.

### Changed
- Dependency updates: Bootstrap 5.3.9, Node.js 26.13.1, pagy 43.8.2, minitest 6.1.0, sass 1.108.2.

## [0.15.8] - 2026-11-11

### Fixed
- Cancelling a Bambu print ends that job. The next print no longer stays on
  Attention while the printer is actually printing.

## [0.15.7] - 2026-11-11

### Fixed
- Bambu print previews on a P2S use the printer's live plate image, the same
  one Bambu Studio shows, instead of a project file that stays on internal storage.

## [0.15.6] - 2026-11-11

### Fixed
- Bambu print previews are fetched when the printer reports the internal gcode
  path instead of the project file. The lookup is logged with the path it tried.
- Camera photos record their dimensions. The image library binding is installed.

## [0.15.5] - 2026-11-11

### Fixed
- P2S camera snapshots no longer pass ffmpeg a flag it rejects, so the stream can
  actually be opened.
- An offline printer no longer fills the Sidekiq log. A connection failure is
  recorded once, and retries do not keep contacting a printer that was just
  confirmed down.

## [0.15.4] - 2026-11-11

### Fixed
- Photo capture logs each Bambu camera attempt in the Sidekiq log, including ffmpeg's
  error. Printers that are already offline and have no camera are no longer polled for a
  picture every minute.

## [0.15.3] - 2026-11-11

### Fixed
- P2S camera snapshots no longer wait for ffmpeg to buffer several seconds of video
  before saving a frame. A failed grab is logged with the printer name and ffmpeg's own error.

## [0.15.2] - 2026-11-11

### Added
- Adding a Bambu Lab printer explains how to turn the camera on: LAN Only Liveview for
  P2S, X, and H series, and LAN Only mode for P1 and A1.

### Changed
- Pause, Resume, and Stop print sit together on the printer page. The more menu only
  holds controls that do not fit the current screen.
- The Bambu printer form no longer asks for a Home Assistant base sensor or a camera URL.

## [0.15.1] - 2026-11-11

### Fixed
- Bambu nozzle temperature on a P2S (and H2) is shown in degrees. Firmware packs
  the target into the same integer, which was being displayed as a number in the millions.
- A P2S camera frame is kept when ffmpeg has already written it and is still holding
  the stream open. LAN Only Liveview has to be on or the camera port stays closed.

## [0.15.0] - 2026-11-10

### Added
- Bambu Lab printers in LAN-only mode with Developer Mode on can be tracked alongside Prusa printers:
  job status, temperatures, the loaded filament, camera snapshots, and print history. Admins add one
  from the printer form (serial number, LAN access code, and model) and can pause, resume, stop, or
  start a sliced `.3mf` from the printer page. The printer's model picks the camera (P2S, X, and H
  series over RTSPS; P1 and A1 over the JPEG stream). Home Assistant still wins for enclosure
  temperature when a sensor is configured.

## [0.14.0] - 2026-11-04

### Added
- Error and attention events can now carry the explanation Prusa Connect shows for them (printer state
  reason, failure tags, and Connect notifications), appended to the event in the job timeline. Admins paste
  a Prusa account refresh token under Settings → Prusa Connect account and set each printer's Connect UUID.
  This uses Connect's unofficial web API, so it is best-effort and never affects polling.
- Admins can submit a job from a printer's page: choose a `.gcode` or `.bgcode` file and it is
  uploaded to the printer's USB storage and started. Refused unless the printer is idle.
- Admins can pause, resume, or stop the current print from a printer's page. The controls are
  never shown to non-admins, and the printer's own state is checked before any command is sent.

## [0.13.1] - 2026-10-20

### Added
- A nightly cleanup job deletes camera photos and preview images older than a configurable age
  (default 3 months). Admins can also opt in to deleting finished job history older than a
  configurable age (default 12 months) under Settings → Data retention.

### Changed
- Upgraded Ruby to 4.0.9 in the release workflow and Node to 26.13.0 in the Docker images, and refreshed
  remaining gems and JavaScript dependencies to their latest versions.

## [0.13.0] - 2026-10-19

### Changed
- Test suite now runs on Minitest 6 (with the `minitest-mock` gem that Rails still requires).
- Upgraded pagination to Pagy 43; the jobs and events pagers look and behave the same (page size 25,
  filters preserved, Turbo advance on the events pager).
- Upgraded Ruby to 4.0.7 (Docker images, CI, release workflow, RuboCop target) with refreshed gems and Bundler 4.

### Fixed
- Cancelling a release run now actually stops the image build and publish.

### Security
- Dev-time CSS watcher no longer pulls in the vulnerable `braces` package (forced `chokidar` 4 under
  `nodemon`).

## [0.12.4] - 2026-10-18

### Fixed
- Pushing a `vX.Y.Z` tag now builds and publishes the Docker image again (the build jobs were being
  skipped since the manual release trigger was added).

## [0.12.3] - 2026-10-18

### Changed
- Updated Ruby to 3.4.11 (including Docker images and the release workflow) and refreshed gem and
  JS dependencies (Rails 8.1.4, Sidekiq 8.1.7, pg 1.7.0, and others).

## [0.12.2] - 2026-10-17

### Added
- **Jobs page filters** — a filter bar groups filters into Status (all job statuses, stackable),
  Printer (one chip per printer, shown when there are multiple), Who ("My prints", when logged in),
  and Date range (started-after / started-before datetime pickers). Active filters stack freely;
  an active-filter count with a "Clear all" link appears in the page subtitle when any filter is on.
- **Manual release trigger** — the Release workflow can now be run from the GitHub Actions UI
  (Actions → Release → Run workflow) with a `bump` input (`patch` / `minor` / `major`, default
  `patch`); it bumps `VERSION`, inserts a dated entry in `CHANGELOG.md`, commits, and tags
  automatically.

## [0.12.1] - 2026-08-07

### Changed
- **Claim** now opens a modal offering a normal claim or a private one, each with a short
  explanation, instead of showing two buttons side by side. Clear already worked this way.

## [0.12.0] - 2026-08-07

### Added
- **Claim (private)** button next to Claim, which claims a print and marks it private. A
  private print hides its filename, owner, progress, preview, and camera photos from everyone
  except its owner and admins — on the dashboard, job and printer pages, the JSON status
  endpoints, and the printer camera image. Releasing the print makes it public again. A pickup
  label printed for a private print carries neither the owner's name nor the filename — just
  "Private print", the printer, status, and print times. Everything else about the print —
  printer, status, temperatures, timings — stays visible.
- **Clear (no receipt)** button on the clear print form, which marks a print cleared and
  successful without sending anything to the label printer. It is available even when no
  label printer is configured, so prints can be cleared on a setup without one.

### Changed
- The public dashboard no longer shows print filenames to anonymous visitors from outside the
  internal network. Printer state, status, progress, temperatures, and photos are unchanged.
  Visitors on the internal network and signed-in users still see filenames.
- Updated Ruby gem dependencies, including Rails 8.1.3.1, Thruster 0.1.23, and
  selenium-webdriver 4.46.0.

## [0.11.0] - 2026-07-13

### Added
- User PII (email, name, username, Slack id/handle) is encrypted at rest via Active Record encryption.

### Changed
- Existing user PII and printer credentials (PrusaLink key, Prusa Connect token) are migrated to encrypted storage on deploy.

## [0.10.0] - 2026-07-13

### Added
- Prusa Connect camera uploads: configure a per-printer camera token and new photos (progress, idle, and event snapshots) are uploaded automatically, respecting Prusa Connect's 10-second rate limit.

## [0.9.0] - 2026-06-30

### Added
- AR printer status view now shows imagery: a **Current / Preview** pill lets you switch between the printer's live camera snapshot (shown by default) and the gcode preview thumbnail from the current or most recent print.

### Changed
- `/printers.json` now includes `snapshot_url` (camera snapshot, when a camera is configured) and `preview_url` (current/previous print preview image) for each printer.

## [0.8.0] - 2026-06-30

### Added
- Augmented reality printer status view: a new **AR** navbar link opens a full-screen AR.js scene that overlays live status (progress, state, ETA, enclosure/ambient temperatures, material, and active file) on a printer when you point your camera at its marker. Printable markers (`marker-0`–`marker-6`) map to printers in name order.

## [0.6.12] - 2026-06-15

### Fixed
- Slack print notifications now upload photos as `final.jpg` with an image content type so they render inline instead of as binary attachments when Prusa preview filenames use 8.3-style names.

## [0.6.11] - 2026-06-10

### Fixed
- Local password sign-in now resets the session before establishing the user session, closing a session-fixation gap.
- Authentik sign-in clears stale Slack linkage when the `slack` claim is no longer returned.

### Changed
- Local password sign-in is rate-limited after repeated failures.
- Status JSON omits user emails for anonymous internal-network clients; signed-in users still receive emails.
- Removed unused `ADMIN_EMAILS` configuration.
- Reverse-proxy trust is documented and configurable via `TRUSTED_PROXY_CIDRS`.
- Authentik sign-in warns when a returning admin is demoted because `is_admin` is missing or false.

## [0.6.10] - 2026-06-10

### Changed
- Updated Ruby gem dependencies, including Sidekiq 8.1.6, Puma 8.0.2, and openid_connect 2.5.0.

## [0.6.9] - 2026-06-10

### Fixed
- **Dashboard** long job filenames now wrap inside each printer card instead of overflowing into neighboring columns on narrow screens.

## [0.6.8] - 2026-06-05

### Fixed
- **Print timeline** segments and color key now actually show their colors. The status/mark CSS classes emitted in the markup (`job-timeline-segment--*`, `job-timeline-mark--*`) never matched the BEM selectors defined in the stylesheet (`job-timeline__segment--*`, `job-timeline__mark--*`), so every colored rule was silently dead. Added a regression test asserting every emitted timeline class has a matching stylesheet rule.

## [0.6.7] - 2026-06-05

### Changed
- **Print timeline** now uses solid status colors that no longer depend on theme variables, places a single letter directly under each event mark, and shows two compact legends below the bar: a color key for the states drawn and an alphabetical key of only the event letters actually used.

## [0.6.6] - 2026-06-05

### Fixed
- **Print timeline** shows distinct colored status patches (printing, attention/error, paused) sized by duration, with a first-letter label on every event below the bar.

## [0.6.5] - 2026-06-05

### Added
- **Print timeline** on job and printer pages: a full-width bar under print photos showing colored status segments (printing, attention/error, paused) and event markers from start through end or now.

## [0.6.4] - 2026-05-30

### Added
- **Attention events by printer** report with table and chart for the last 7 days, 30 days, and all time.
- **Unclaimed** row on the print-time-by-user report for terminal jobs with no owner.

### Changed
- Reports index and sub-navigation cover print-time and attention reports together.

## [0.6.3] - 2026-05-30

### Fixed
- RuboCop lint: use slash-delimited regex in events controller test.

## [0.6.2] - 2026-05-30

### Fixed
- Report charts now render grouped bars correctly by using Chartkick's multi-series data format.

## [0.6.1] - 2026-05-30

### Fixed
- Events filter chips are mutually exclusive: selecting one replaces any other instead of combining with OR.

## [0.6.0] - 2026-05-30

### Added
- Admin **Reports** section with cumulative print time by printer, user, and filament for the last 7 days, 30 days, and all time — each report includes a table and grouped bar chart.
- `users.total_print_seconds` stores each member's all-time claimed print time, backfilled from existing jobs and kept in sync as jobs finish or change owner; shown on the Users index.

## [0.5.1] - 2026-05-30

### Changed
- Login page hides the local account form behind a collapsed disclosure when Authentik is configured, so Authentik stays the primary sign-in path.

## [0.5.0] - 2026-05-30

### Added
- Admin **Users** index with claimed jobs, last login, and Authentik-sourced admin and Prusa training state synced at sign-in.

## [0.4.13] - 2026-05-30

### Added
- **Events** page in the navbar: paginated list of job events and filament changes across all printers, with filter chips for start, end, attention, and filament change.
- Filament changes on a toolhead are recorded as printer events when polling detects new material.
- Footer links to `printers.json`, `jobs.json`, and `events.json` for signed-in users and internal-network visitors.

### Changed
- Jobs and Events indexes hide pagination when everything fits on one page.

## [0.4.12] - 2026-05-30

### Added
- Jobs index shows small preview and snapshot thumbnails at the start of each row, with placeholders when missing.

### Changed
- Dashboard printing cards show the current job filename and progress bar instead of a separate availability label.
- Printer status prefers the active job state over a stale idle operational state, and shows **unavailable** when PrusaLink is unreachable.

## [0.4.11] - 2026-05-30

### Changed
- Authentik OIDC requests `is_admin` as a scope instead of a userinfo claim.

## [0.4.10] - 2026-05-30

### Changed
- Authentik sign-in syncs admin status only from the `is_admin` claim. Users without it are demoted on login, even if they were admin before. `ADMIN_EMAILS` no longer grants admin on Authentik login.

## [0.4.9] - 2026-05-30

### Changed
- Dashboard shows **PDX Hackerspace** above a smaller live clock (still overridable via app settings).
- Sign-in page puts highlighted Authentik first; email/password login is labeled **Local accounts**.
- Email and Slack notification preferences both default to on for new users.

## [0.4.8] - 2026-05-30

### Fixed
- Docker production image build: load `AppTlsConfig` before `production.rb` runs so `assets:precompile` succeeds.

## [0.4.7] - 2026-05-30

### Fixed
- Authentik sign-in no longer shows a stale "session expired / Invalid state" warning after a successful login.
- OAuth state is less likely to be lost behind HTTPS reverse proxies: when `APP_PROTOCOL=https`, session cookies default to Secure and `RAILS_ASSUME_SSL` defaults to on.

## [0.4.6] - 2026-05-30

### Changed
- Rebrand the UI to **3D Printer History**; the public dashboard shows a larger live clock instead of a page title.
- Footer always links to PDX Hackerspace and GitHub, in addition to any configured footer text/link.
- Remote anonymous visitors see Sign in aligned to the right when Jobs/Printers nav is hidden.
- Idle printer status dots are green when PrusaLink is reachable and red when it is not.

## [0.4.5] - 2026-05-30

### Fixed
- Slack file upload requests use form encoding for `files.getUploadURLExternal` and multipart upload to the presigned URL (fixes `invalid_arguments` after v2 migration).
- The printer dashboard at `/` is public again; sign-in is only required for jobs, printers, and other pages when visiting from outside `INTERNAL_NETWORKS`.

## [0.4.2] - 2026-05-30

### Fixed
- Slack file DMs resolve the bot–user IM channel via `conversations.open` before upload (`channel_id` must be `D…`, not `U…`).

### Changed
- Slack bot token docs now list `im:write` alongside `chat:write` and `files:write`.

## [0.4.1] - 2026-05-30

### Fixed
- Slack print notifications with photos failed with `method_deprecated` after Slack retired `files.upload`; uploads now use Slack's v2 file API.

## [0.4.0] - 2026-05-29

### Added
- `INTERNAL_NETWORKS` env var: comma-separated IPv4 CIDR blocks (e.g. `192.168.0.0/24`) for a relaxed LAN posture. Visitors from those networks can view the dashboard, jobs, and printers, and clear or unclear prints without signing in. Client IP is taken from `X-Forwarded-For` through trusted reverse proxies.

### Changed
- Anonymous access from the public internet now requires sign-in for status pages. Claiming prints and all settings remain login- or admin-gated everywhere.

## [0.3.20] - 2026-05-29

### Added
- Usernames synced from Authentik `nickname` on sign-in; shown in the UI instead of full names.

### Changed
- Print job owner section shows username only — Slack details remain on your profile page.

## [0.3.19] - 2026-05-29

### Fixed
- Rails 8.1 deprecation warning for `ActiveSupport::Configurable` from OmniAuth CSRF protection (upgraded `omniauth-rails_csrf_protection` to 2.x).

## [0.3.18] - 2026-05-29

### Fixed
- Cleared-print thermal labels print landscape with full filename and compact start/finish line.

## [0.3.17] - 2026-05-29

### Added
- Admin **Unclear print** action to reset a cleared print so it can be cleared again.

## [0.3.16] - 2026-05-29

### Changed
- Authentik OIDC requests the `slack` scope and syncs Slack linkage only from the `slack` claim.

## [0.3.15] - 2026-05-29

### Added
- `SMTP_SSL=false` for plain-text SMTP to local mail servers without TLS/SSL.

## [0.3.14] - 2026-05-29

### Changed
- Authentik OIDC requests `has_slack` as a scope; only `is_admin` is requested as a claim.

## [0.3.13] - 2026-05-29

### Fixed
- Authentik OmniAuth strategy no longer conflicts with Zeitwerk autoloading in CI.

## [0.3.12] - 2026-05-29

### Added
- Dashboard printer images use green, blue, or red outlines for idle/available, printing, and attention states.
- Authentik OIDC sign-in syncs `is_admin`, `has_slack`, and `slack` claims on every login.
- Optional `AUTHENTIK_DEBUG` logging for Authentik OIDC authorize params and HTTP JSON bodies.

### Changed
- SMTP host configuration env var renamed from `SMTP_ADDRESS` to `SMTP_SERVER`.

## [0.2.1] - 2026-05-28

### Added
- Idle dashboard cards show the last job preview, filename, completion time, and status.

### Changed
- Anonymous visitors see only the printer dashboard and sign-in link in the navbar.
- Printer detail integrations section is visible to admins only.

## [0.2.0] - 2026-05-28

### Added
- Configurable dashboard heading, footer text, and footer link in Settings.
- Expanded kiosk-style dashboard with four printers across, live clock, photo and preview images, availability, temperature table, and material/nozzle summary.

### Changed
- Home page dashboard layout redesigned to match the shop display: centered heading, printer cards with camera/preview placeholders, and simplified footer.

## [0.1.22] - 2026-05-28

### Added
- Job progress bar and estimated finish time synced from PrusaLink status/job telemetry.
- Dashboard printer cards with status, progress, filament/nozzle, and small preview/camera thumbnails.
- Footer version always reads from the embedded `VERSION` file.

## [0.1.19] - 2026-05-27

### Fixed
- Treat `/api/printer` `telemetry.material` as the loaded filament source of truth, always applied to T0 ahead of gcode file metadata.

## [0.1.18] - 2026-05-27

### Fixed
- Active Storage images (print preview, camera photos, progress photos) no longer break after live Turbo updates rewrote URLs to `example.com`.
- Production default `APP_HOST` fallback is now `localhost` instead of `example.com`.

### Added
- Pretty-printed PrusaLink JSON logged on every API fetch (`[PrusaLink JSON]` in logs).
- Parsed print head summary logged after each poll (`[PrinterHeadSync]`).
- Additional filament metadata key formats: bracket suffixes, `printing_filament_types`, and per-tool `info.tools` hash.

## [0.1.17] - 2026-05-27

### Fixed
- Parse PrusaLink gcode metadata using snake_case keys and per-tool arrays (`filament_type`, `nozzle_diameter per tool`).
- Fetch file metadata from PrusaLink when the job endpoint omits the meta block.
- Read idle nozzle size from `/api/v1/info` and loaded material from the legacy `/api/printer` endpoint.
- Persist printer-level print head state on every poll so nozzle and material stay visible when idle.

### Added
- Print head summary in the printer page header.
- Loaded print heads shown on the idle printer status card.

## [0.1.16] - 2026-05-26

### Added
- Site footer with app version and GitHub repository link.

### Fixed
- Hide the printer page camera section when no camera URL is configured.

## [0.1.15] - 2026-05-26

### Added
- Minute-by-minute camera captures stored as `PhotoCapture` records.
- Job photo gallery with start/finish defaults and browsable progress photos.
- Always-visible print head and material info on the printer page sidebar.
- Idle printers keep only their latest camera photo; active jobs retain all progress photos.

## [0.1.14] - 2026-05-26

### Added
- Live camera on the printer page, fetched from the configured camera URL via a server-side proxy.
- PrusaLink camera snap as a fallback when no camera URL is configured.

### Fixed
- Live PrusaLink telemetry when the job endpoint is empty but status includes job data.
- Active job detection for `BUSY` printer state and status-only job payloads.
- Camera URLs with HTTP basic auth.

## [0.1.13] - 2026-05-26

### Added
- Print head and material details on printer and job pages, tied to the job being shown.

## [0.1.12] - 2026-05-26

### Added
- Print preview image from PrusaLink G-code thumbnail, captured once at job start.
- Rolling camera snapshot on active jobs (updated each poll while printing).
- Preview and camera images on the printer page (while printing) and job page.
- PrusaLink connectivity dot on the dashboard printer list.

## [0.1.11] - 2026-05-26

### Added
- Temperature chart on the job show page (bed, enclosure, ambient, tool heads).
- PrusaLink connectivity dot on the printer page (green = reachable, red = failed).
- Masked PrusaLink API key on printer settings once configured.

## [0.1.10] - 2026-05-26

### Fixed
- Print completion now registers when PrusaLink reports `FINISHED` but the job
  API is already empty (common after a print ends).

### Added
- Live printer page updates via Action Cable + Turbo Streams (refreshes every poll).
- Expanded printer page: full job details, tool heads, job events, temperature
  charts (Chartkick), and environment readings.
- Tool metadata sync from PrusaLink job file meta during polling.

## [0.1.9] - 2026-05-26

### Fixed
- Gracefully degrade when v0.1.7 environment columns are not migrated yet: status
  and ambient display fall back to job-based data instead of raising 500.

## [0.1.8] - 2026-05-26

### Fixed
- Docker entrypoint now runs `db:prepare` when the app starts via `./bin/thrust
  ./bin/rails server`, so migrations apply automatically on deploy.

## [0.1.7] - 2026-05-26

### Fixed
- Printers now report idle when PrusaLink returns IDLE/READY: active jobs are
  finalized and `operational_state` is updated on every poll.

### Changed
- Ambient temperature is always shown on the printer page (Environment card),
  updated on every poll even when no job is running.

## [0.1.6] - 2026-05-25

### Fixed
- Stop forcing HTTPS in production: `RAILS_FORCE_SSL` now defaults to off, session
  cookies default to non-Secure, and `APP_PROTOCOL` defaults to `http`. Set the
  TLS env vars explicitly when you want to require HTTPS.

### Changed
- Configurable `TIMEZONE` env var for displaying job timestamps; hover tooltips
  use a precise local-time format.

## [0.1.5] - 2026-05-26

### Fixed
- Login CSRF failures behind a reverse proxy: stop using `assume_ssl` by default,
  trust proxy networks, and honor `X-Forwarded-Proto` so session cookies are
  only marked Secure for HTTPS clients.

## [0.1.4] - 2026-05-26

### Fixed
- Release workflow manifest merge: build fully qualified `image@sha256:digest`
  sources instead of passing bare hash filenames to `imagetools create`.

## [0.1.3] - 2026-05-26

### Fixed
- System dark mode now follows OS preference via Bootstrap `$color-mode-type:
  media-query`; removed the navbar-only dark override that caused unreadable
  light-on-light text.
- Local admin login behind a TLS-terminating reverse proxy: disable CSRF origin
  scheme check in production, disable Turbo on the login form, add `APP_HOST`.

## [0.1.2] - 2026-05-26

### Changed
- Speed up release Docker builds: BuildKit cache mounts for apt, Bundler, and
  Yarn; prebuilt Node binaries instead of node-build; parallel native amd64/arm64
  builds on GitHub Actions with per-platform GHA and registry layer caches.

## [0.1.1] - 2026-05-26

### Added
- System-default light/dark mode via Bootstrap `data-bs-theme="auto"`.
- Optional local admin login configured with `LOCAL_ADMIN_EMAIL` and
  `LOCAL_ADMIN_PASSWORD` in `.env`.

### Changed
- Bootstrap upgraded from 5.2.3 to 5.3.3 for native color-mode support.

## [0.1.0] - 2026-05-25

### Added
- Initial Rails 8.1 skeleton (Ruby 3.3.11, PostgreSQL 18, Redis 8, Sidekiq 8).
- Bootstrap 5.2.3 + Bootstrap Icons via cssbundling-rails and importmap-rails.
- Sidekiq Web UI mounted at `/sidekiq`, admin-gated, sidekiq-cron support via
  `config/schedule.yml`.
- Pagy for pagination, dotenv-rails for env loading.
- Docker stacks for development, test, lint, and production (namespaced per
  project so they coexist with other Rails apps on the same host).
- Bind-mounted source for dev/test/lint so changes don't require a rebuild.
- GitHub Actions: `ci.yml` runs RuboCop and the test suite on every push/PR
  (tags excluded); `release.yml` builds and publishes a multi-arch Docker
  image to GHCR on every `v*` tag.
- Domain models: `User`, `Printer`, `Job`, `Tool`, `TelemetryReading`,
  `JobEvent`, `Setting`. `Printer#prusalink_key` is encrypted at rest via
  Active Record encryption.
- PrusaLink and Home Assistant HTTP clients (`app/services/`) plus a
  best-effort camera snapshot service.
- Per-minute polling pipeline: `FanOutPrinterPollsJob` enqueues a
  `PrinterPollJob` per configured printer; `PrinterPoller` writes a new
  `TelemetryReading` and emits a `JobEvent` on every status change. Photos
  are captured asynchronously by `CaptureEventPhotoJob`.
- `HomeAssistantHealthJob` (every 5 minutes) writes Home Assistant
  reachability into the `settings` table for the admin UI.
- Authentication via OmniAuth + Authentik. Three authorization tiers
  enforced consistently in controllers, routes, and views:
  anonymous (read-only status pages), logged-in non-admin (claim/release
  job ownership + "My prints" filter), admin (printer CRUD, app settings,
  Sidekiq UI). `ADMIN_EMAILS` auto-promotes matching users on first login.
- Viewer-aware navbar with a Printers dropdown, Jobs / My prints links,
  admin-only Settings dropdown, and a user menu with sign-in / sign-out.
- Active Storage configured with a persistent disk volume in production
  (`/data/storage`, mounted from `prusa-print-history-storage` in
  `docker-compose.server.yml`).
- Authorization matrix tests for every controller action plus an
  end-to-end integration test that walks all three tiers.
