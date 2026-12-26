# Prusa Print History

[![CI](https://img.shields.io/github/actions/workflow/status/romkey/pdxhackerspace-prusa-print-history/ci.yml?label=CI)](https://github.com/romkey/pdxhackerspace-prusa-print-history/actions/workflows/ci.yml)
[![Lint](https://img.shields.io/github/actions/workflow/status/romkey/pdxhackerspace-prusa-print-history/ci.yml?label=lint)](https://github.com/romkey/pdxhackerspace-prusa-print-history/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/actions/workflow/status/romkey/pdxhackerspace-prusa-print-history/release.yml?label=release)](https://github.com/romkey/pdxhackerspace-prusa-print-history/actions/workflows/release.yml)
[![Version](https://img.shields.io/github/v/tag/romkey/pdxhackerspace-prusa-print-history?label=version&sort=semver)](https://github.com/romkey/pdxhackerspace-prusa-print-history/releases)
[![Ruby](https://img.shields.io/badge/Ruby-4.0.10-red?logo=ruby&logoColor=white)](https://www.ruby-lang.org/)
[![Rails](https://img.shields.io/badge/Rails-8.1-red?logo=rubyonrails&logoColor=white)](https://rubyonrails.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Rails application that tracks and reports the printing history of Prusa and
Bambu Lab 3D printers. It polls each printer for job and temperature data,
layers in enclosure / humidity / ambient readings from Home Assistant, grabs a
camera snapshot on every status change, keeps a service log of problems and
repairs, and serves it all behind a viewer-aware UI:

| Tier                    | Access                                                                 |
|-------------------------|------------------------------------------------------------------------|
| Anonymous (off internal networks) | Public printer dashboard at `/` only.                                |
| Anonymous (on `INTERNAL_NETWORKS`) | Dashboard, the `/kiosk` wall display, jobs, printers, and the service log; can clear prints and report a problem. |
| Logged-in non-admin     | All of the above, plus claim/release a job, a "My prints" filter, log a repair, and mark a printer out of service. |
| Admin                   | All of the above, plus add/edit/delete printers, app settings, Sidekiq.|

## Requirements

- Ruby 4.0.10
- Node 26.x (for Bootstrap / Sass build)
- PostgreSQL 18
- Redis 8 (Sidekiq + ActiveJob)
- Docker + Docker Compose v2
- `ffmpeg` and `curl`, for Bambu camera snapshots and file transfer (both are
  in the Docker images)

All of the above are baked into the Docker images, so a working Docker
install is enough for local development.

## Stack

| Layer       | Choice                                            |
|-------------|---------------------------------------------------|
| Web         | Rails 8.1, Puma + Thruster                        |
| Database    | PostgreSQL 18 (`pg` gem)                          |
| Background  | Sidekiq 8 + sidekiq-cron, Redis 8                 |
| Auth        | OmniAuth + Authentik (OIDC)                       |
| Frontend    | Bootstrap 5.3.9, Bootstrap Icons, Hotwire (Turbo + Stimulus), importmap-rails |
| Asset build | cssbundling-rails (Sass via Yarn)                 |
| Test        | Minitest, Capybara + Selenium                     |
| Lint        | RuboCop (rails / performance / minitest plugins)  |

## Required environment

The application reads its configuration from `.env` in development/test
and the process environment in production. See [.env.example](.env.example)
for the full list; the values you must set on a fresh install are:

- `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`,
  `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY`,
  `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` &mdash; generate with
  `docker compose -f docker-compose.dev.yml --profile tools run --rm shell
  bin/rails db:encryption:init` and copy the values into `.env`.
- `HOME_ASSISTANT_URL` and `HOME_ASSISTANT_TOKEN` &mdash; long-lived
  access token from a Home Assistant user. **Settings → Home Assistant**
  shows its health so you can confirm connectivity.
- `AUTHENTIK_ISSUER`, `AUTHENTIK_CLIENT_ID`, `AUTHENTIK_CLIENT_SECRET`,
  `AUTHENTIK_REDIRECT_URI` &mdash; OpenID Connect credentials from your
  Authentik application. Admin access is granted only when Authentik
  returns `is_admin: true` in the OIDC userinfo response when the user has admin access.
  Optionally return a `member_id` claim: a stable identifier for the member that does not
  change with their email or username. Keyfob kiosks use it to start API sessions for
  members (see [JSON API](#json-api)); it is read at each sign-in.
- `LOCAL_ADMIN_EMAIL`, `LOCAL_ADMIN_PASSWORD`, and optionally
  `LOCAL_ADMIN_NAME` — when email and password are both set, the login
  page shows a password form that signs in as a local admin account
  (no Authentik required). Useful for single-user or offline setups.
- `TIMEZONE` — IANA timezone name (e.g. `America/Los_Angeles`) used
  for displaying job timestamps and relative times. Defaults to `UTC`.
- `SMTP_SERVER`, `MAIL_FROM`, and related `SMTP_*` vars — required for
  email notifications. Each user chooses email vs Slack under
  **Notifications** in the account menu. Without `SMTP_SERVER`, email is
  not offered. In development without SMTP, outgoing mail is written to
  `tmp/mail/` instead.
- `METRICS_TOKEN` — optional; enables the [Prometheus `/metrics` endpoint](#prometheus-metrics).
- `SLACK_API_TOKEN` — bot token with `chat:write`, `files:write`, and `im:write`;
  used to DM claimants who opt in and have a Slack user ID on their profile.

## Prometheus metrics

`GET /metrics` serves Prometheus text-format metrics. It is disabled (404) until you set
`METRICS_TOKEN`; generate one with `openssl rand -hex 32`. Requests must send it as a bearer
token. The token is not accepted in the query string, and the endpoint ignores logins and
`INTERNAL_NETWORKS`.

```yaml
scrape_configs:
  - job_name: prusa-print-history
    metrics_path: /metrics
    authorization:
      credentials: <METRICS_TOKEN>
    static_configs:
      - targets: ['prusa-history.example.com']
```

Metrics are prefixed `prusa_history_`:

- **App:** `build_info{version}`, `scrape_duration_seconds`.
- **Users:** `users`, `admin_users`, `users_active_30d`, `users_trained_on_prusa`,
  `user_print_seconds`.
- **Printers** (label `printer`): `printers{printer_type}`, `printers_by_state{state}`,
  `printer_state{printer,state}`, `printer_reachable`, `printer_out_of_service`,
  `printer_reliability_score` (only once a printer has enough jobs), `printer_jobs_90d`, `printer_attentions_90d`, and ambient, enclosure temperature
  and humidity gauges.
- **Jobs:** `jobs{status}`, `jobs_by_printer{printer,status}`, `jobs_cleared{outcome}`,
  `job_failures{reason}`, `jobs_private`, `jobs_unclaimed`, `print_seconds{printer}`,
  `filament_grams{printer}`, `job_events{event_type}`, `photo_captures`, and the
  `jobs_within_duration{le}` (cumulative counts) and `job_duration_seconds_sum` for finished
  and cancelled jobs. These are gauges recomputed on each scrape, not Prometheus counters or
  histograms, because deleting or reassigning a job can lower them.
- **Service log:** `service_open_problems{printer}`, `service_entries{kind}`.
- **Infrastructure:** `home_assistant_ok`, `home_assistant_last_poll_timestamp_seconds`,
  `label_printers{status}`, and Sidekiq `sidekiq_processes`, `sidekiq_busy`, `sidekiq_enqueued`,
  `sidekiq_retries`, `sidekiq_dead`, `sidekiq_processed_total`, `sidekiq_failed_total`,
  `sidekiq_queue_latency_seconds{queue}`. If Redis can't be read, `sidekiq_up 0` is emitted instead.

## Bambu Lab printers (LAN Developer Mode)

Bambu printers are polled the same way as Prusa printers: once a minute for
status, temperatures, the loaded filament, and a camera frame. There is no
Bambu cloud account. On the printer, turn on **LAN Only** mode and then
**Developer Mode** (reads work with LAN Only; pause, resume, stop, and starting
a print need Developer Mode too).

Add the printer as **Bambu Lab (LAN)** and set:

- **Hostname or IP** the app can reach
- **Serial number**
- **LAN access code** (8 characters, stored encrypted)
- **Model** (`P2S`, `X1C`, `P1S`, `A1`, `H2D`, …). This chooses the camera
  transport and whether the chamber temperature is a real sensor. P2S, X, and
  H series use RTSPS on port 322. P1 and A1 use the JPEG stream on port 6000.
  An unknown model tries both. On a P2S, X, or H printer, also turn on
  **LAN Only Liveview** or the camera port stays closed.

The app also uses MQTT on port 8883 and FTPS on port 990. Those ports have to
be reachable from the app container. The print preview is the plate image
Studio shows for the current job. On a P2S, X, or H printer that image is read
from the printer over port 6000, because the sliced project stays on internal
storage that FTPS cannot see. Other models use the plate image inside the
project file when that file is on the printer. A manual camera URL still overrides the
printer's own camera. Home Assistant enclosure readings still win when a
sensor is configured; otherwise a printer that reports a chamber temperature
(P2S, P1S, X, H) fills that in.

Admins can pause, resume, stop, or upload a sliced `.3mf` from the printer
page. A one-color print uses the external spool when the printer has that
selected, and otherwise the selected AMS tray. A multi-color print needs one
loaded AMS tray per filament, mapped in tray order. Prusa Connect is not used
for Bambu printers.

## Prusa Connect error details (optional)

Besides uploading camera snapshots, the app can read the explanation Prusa Connect shows for a failed
print. This uses Connect's unofficial, reverse-engineered web API (see
[prusa-connect-sdk-client](https://github.com/dcode/python-prusa-connect-sdk-client)), so it may break
without notice and is strictly best-effort.

1. Log in once with a tool that speaks Prusa's OAuth flow (e.g. `prusactl auth login`) and copy the refresh token.
2. Paste it under **Settings → Prusa Connect** (stored encrypted; rotated automatically).
3. Set each printer's **Prusa Connect printer UUID** on its edit page.

Optional env overrides: `PRUSA_CONNECT_API_URL`, `PRUSA_ACCOUNT_TOKEN_URL`.

## Stuck filament detection check (optional)

After every print, and hourly while a printer isn't busy, the app asks each Prusa printer whether stuck
filament detection is on (`M591`). If it's off, the app turns it on permanently (`M591 S1 P`) and adds an
automatic entry to the printer's service log. The printer page shows the last answer, or that the printer
didn't reply.

The question goes out through Prusa Connect's `SEND_GCODE` command, because PrusaLink can only run G-code as
a print. The printer answers over syslog, to the `syslog` container (`bin/rails syslog:listen`).

1. Set up Prusa Connect as above, including each printer's UUID. The printer also needs its PrusaLink key.
2. Run the `syslog` service from the compose file, after setting its address (see
   [Syslog container network](#syslog-container-network)). It listens on UDP `SYSLOG_PORT` (default 13514, the
   firmware's default). The printers must be able to reach it. Syslog has no authentication, so keep it off the
   internet.
3. On each printer, in the metrics and log settings, allow metrics, set the host to `SYSLOG_IP_ADDRESS` (in
   development, the Docker host's address), and set the syslog port to `SYSLOG_PORT`.

Admins can also check by hand on a printer's page. **Check now** uses Prusa Connect. **Check with PrusaLink**
needs only the PrusaLink key and a USB drive in the printer: it uploads `filament-check.gcode` and prints it.
That moves the head away from the bed, replaces the finished print on the printer's screen, and shows up in Prusa
Connect's history, so it's never done automatically. The app doesn't record it as a job.

Printers without a load cell (such as the MINI) don't have this feature and show **Not supported**.

### Syslog container network

In `docker-compose.server.yml` the `syslog` container has its own IP and MAC address on the printers' network
(a Docker macvlan network), so it never competes with a syslog server on the Docker host. This needs Docker Engine 28
and Compose 2.33.1 or later, and a wired host interface. Set these in the env file; the stack won't start without the
first five:

| Variable | Meaning |
|---|---|
| `SYSLOG_PARENT_INTERFACE` | Host interface on the printers' network, e.g. `eth0`, or `eth0.20` for tagged VLAN 20 |
| `SYSLOG_SUBNET` | That network, e.g. `192.168.1.0/24` |
| `SYSLOG_GATEWAY` | Its router, e.g. `192.168.1.1` |
| `SYSLOG_IP_ADDRESS` | An unused address in it, outside the DHCP range or reserved |
| `SYSLOG_MAC_ADDRESS` | An unused MAC address starting with `02`, e.g. `02:42:c0:a8:01:32` |
| `SYSLOG_PORT` | UDP port to listen on (default 13514) |
| `SYSLOG_DATABASE_URL` | Only if the database is on the Docker host; see below |
| `SYSLOG_REDIS_URL` | Only if `REDIS_URL` points at a Redis on the Docker host; see below |

The Docker host and a macvlan container can't reach each other over the LAN. So pinging the container from the host
fails even when it works, and if `DATABASE_URL` uses the host's own LAN address, the container can't reach the
database. In that case set `SYSLOG_DATABASE_URL` to the same URL with `host.docker.internal` as the host; Postgres must
accept connections from Docker's networks. Do the same with `SYSLOG_REDIS_URL` if `REDIS_URL` points at a Redis on the
host; the stack's own Redis needs nothing. If the host is a virtual machine, its virtual switch must allow extra MAC
addresses (promiscuous mode or MAC spoofing).

After changing the interface, subnet or gateway, run `docker compose down` and `up` again so the network is recreated.

## Printer logs (optional)

The `syslog` container stores every log message the printers send. Admins read them under **Printer logs**, with an
explanation of what each known message means above the original text, filters for one printer or problems only, and
a search. Set it up with steps 2 and 3 above; Prusa Connect isn't needed.

Prusa firmware identifies itself in syslog only by MAC address. The app works out which printer that is from the
address it sends from, or from its answer to a stuck filament check. If neither works (Docker can hide the sender's
address), **Printer logs** lists the unknown sender for an admin to assign, and its earlier messages move with it.

Messages are kept for 30 days; change that under **Settings → Data retention**. Metrics are not stored, so give the
printer's metrics port a different number from its syslog port.

## Claim enforcement

**Settings → Training** holds a list of training topics, spelled as in Authentik's `trained_on`
claim, and a table of which printers and filament types require each one. Each printer's edit
page picks which topics it requires (any number, including none), and so does each filament
type. **Enforce claims** (off by default, under **Settings → Claim enforcement**) limits claiming
to members whose `trained_on` claim includes every topic the printer requires and every topic
the print's filament types require, plus admins. While it is on, an unclaimed print is paused
on the printer as soon as the poller sees it start, and again on any later poll that finds it
printing unclaimed (resumed from the printer or a slicer, or already running when enforcement
was turned on); claiming it continues the print. **Pauses before cancelling** (default 3)
caps the claim pauses: continued once more without a claim after the last one, the print is
cancelled. The dashboard and printer page show a large "Paused: waiting for a claim" notice
on a held print, which turns red with a cancellation warning on its last pause. An optional
webhook URL receives a JSON `POST` for each pause, continue and cancel:

```json
{ "event": "print_paused", "reason": "unclaimed", "occurred_at": "…",
  "printer": { "id": 1, "name": "XL" },
  "job": { "id": 42, "status": "paused", "private": false, "url": "…", "filename": "…", "claimed_by": null } }
```

`event` is `print_paused`, `print_continued` or `print_cancelled`. `reasons` lists every reason (`unclaimed`,
`filament_not_allowed`, `claimed`), `reason` is the first one, and `job.filament_problem` says
what was wrong with the filament. Failed deliveries are retried a few times.

Both **Enforce claims** and **Enforce filament types** can also be turned off for a single
printer on its edit page (each is on by default). A setting applies to a printer only while the
global setting is on and the printer's own box is checked. The dashboard and printer pages mark
the printers where each applies ("Claim required", "Filament checked").

## Kiosk wall display

`/kiosk` is a full-screen board for a monitor in the shop, typically a Raspberry Pi running
Chromium in kiosk mode on the internal network (visitors from elsewhere must sign in). It is
laid out for 1920×1080 and fits every printer on one screen in two columns, sizing tiles from the
screen height, so ten printers need no scrolling. Point the Pi at it, e.g.:

```bash
chromium-browser --kiosk --noerrdialogs --disable-infobars --incognito https://printers.example/kiosk
```

Each tile is colored by state: green for available, white for printing, blue for paused, orange
(flashing hard) for needs attention, red for an error, magenta for waiting for a claim, teal for a
finished print still on the bed, black with white text for out of service (with the reason given),
and gray for offline. Unclaimed prints are flagged; on printers that enforce claims they get a
flashing magenta border, and an unclaimed finished print pulses gently. Small chips note
ventilation and hardened or high-flow nozzles.

Those are the defaults. Under **Settings → Kiosk → Tile colors and effects** an admin can set each
state's background, text and accent (border) colors, and pick an effect (flash, pulse border or
glow) with an intensity slider from 0 (no effect) to 10 (fastest). An unclaimed finished print
has its own row. Changes reach the board the next time each printer is polled; **Reset to
defaults** puts back the original look.

On a touchscreen, tapping a tile with a finished (or errored) print still on the bed opens a
dialog naming the printer: **Clear to *location*** clears it as a success and prints a receipt on
the default label printer, and the failure buttons (Spaghetti, Printer jammed, Filament issue,
Blobbed) clear it as failed. Set the location under **Settings → Kiosk**, along with optional
clearing instructions (where cleared prints go, or how to get one off the bed), which the dialog
and the clear buttons on a print's page both show. The dialog closes itself
after a minute untouched.

When every printer is idle (available with nothing left on its bed, offline, or out of service),
the kiosk keeps the board up for a while, then runs the screensaver: one of the images uploaded
under **Settings → Kiosk**, picked at random, drifting around the screen. After each screensaver
the board comes back for a while before the next. The three times (start after, run for, then
wait) are set in minutes on the same page and default to one minute each. A touch, or a printer
starting a print, brings the board back and starts the wait over. Untick **Use** under an image
to pause it without deleting it; with no images in use the board stays up. The same page shows
whether the screensaver would run right now, and if not, which printers are keeping the board up.

Tiles update over the Turbo Stream websocket each time a printer is polled. The page also
re-fetches the whole board every minute and right after the websocket reconnects, and it
reloads itself only after confirming the server is answering, and never while the clear dialog
is open: when a new version is deployed, when the websocket stays down while plain HTTP works,
and every 12 hours. It never needs a keyboard. If no update arrives for three minutes the board fades and the top bar shows when it
last updated (the screensaver stays off while it is). The one thing it can't recover from is the very first page load failing (for
example, the Pi booting before the server is up), so start Chromium after the network is up or
wrap it in a retry.

## Filament types

**Settings → Filament types** lists the filaments the shop uses, seeded with the materials Prusa
and Bambu sell (PLA, PETG, ABS, ASA, TPU, PC, PA, PP, PEI, their carbon- and glass-fiber blends,
and the PVA, PVB, BVOH and HIPS support materials). Each has nozzle and bed temperature
ranges, other names it goes by, and whether it needs a hardened nozzle or ventilation. Each
printer's edit page says whether it has a hardened nozzle and ventilation, and a printer may
print a type unless the type needs something the printer lacks. An admin can override that per
printer (**Customize** next to the printer on the Filament types page): each type can be left
automatic, always allowed, or banned on that printer. The dashboard and printer pages show each
printer's allowed types.

A filament type can also require training (the **Training required** column): while claims are
enforced, a member needs those topics, on top of the printer's, to claim a print that uses it.

Materials come from the print file and the printer (the job's tools) and are matched to a type
by name or alias, ignoring case. A material that starts with a type's name and a space counts
too ("PLA Basic" is PLA), unless its extra words mark it fiber-filled ("Nylon CF" has to match a
CF type by name or alias). A material that matches no type isn't judged.

**Enforce filament types** (off by default, at the top of the Filament types page) pauses a print
when it starts if its printer may not run its filament, including one banned on that printer. The dashboard and printer page flag
the print and say why. It stays paused until someone resumes it on the printer or from the
admin controls, which also clears the flag. A print paused for both reasons isn't continued by
claiming it.

## JSON API

The app has a token-authenticated JSON API under `/api/v1`. It is off until an admin turns it
on under Settings → API and tokens, where token lifetimes, access caps and network rules are
also set. Members and admins create tokens from the API tokens page in the user menu.

Kiosks get a *device* token from an admin and start short per-member sessions by sending
the member's Authentik `member_id`; the kiosk maps keyfobs to member IDs itself.

The full reference is [`docs/api.md`](docs/api.md), also served by the app at
`/api/v1/docs` for people and LLM agents.

## Local development

The dev stack runs Postgres, Redis, the Rails web server, a CSS watcher,
and a Sidekiq worker. Source is bind-mounted into the container at
`/rails`, so host edits show up instantly with no rebuild.

```bash
cp .env.example .env

# First time only — build the dev image
docker compose -f docker-compose.dev.yml build

# First time only — install JS deps + create the database (generates yarn.lock)
docker compose -f docker-compose.dev.yml --profile tools run --rm shell \
  bash -c "yarn install && bin/rails db:prepare"

# Run the full stack
docker compose -f docker-compose.dev.yml up
```

App at <http://localhost:3000>, Sidekiq UI at <http://localhost:3000/sidekiq>.

Other helpers:

```bash
# Rails console
docker compose -f docker-compose.dev.yml --profile tools run --rm console

# Run a migration
docker compose -f docker-compose.dev.yml --profile tools run --rm migrate

# Drop into a shell
docker compose -f docker-compose.dev.yml --profile tools run --rm shell
```

All container names, networks, and volumes are prefixed with
`prusa-print-history-dev-` so they don't collide with other Rails projects
on the same machine.

## Tests

```bash
docker compose -f docker-compose.test.yml run --rm test
```

This creates a throwaway test database (Postgres on a tmpfs), runs
`bin/rails db:test:prepare`, then `bin/rails test`. Pass extra args to
target a subset:

```bash
docker compose -f docker-compose.test.yml run --rm test bin/rails test test/models
```

If you change the test image (e.g. Ruby version, system packages), force
a rebuild:

```bash
docker compose -f docker-compose.test.build.yml build
docker compose -f docker-compose.test.build.yml run --rm test
```

## Lint

```bash
# Build the lint image once
docker compose -f docker-compose.lint.build.yml build rubocop

# Subsequent runs are fast — bind-mounted source, no rebuild
docker compose -f docker-compose.lint.yml run --rm rubocop
```

To auto-correct:

```bash
docker compose -f docker-compose.lint.yml run --rm rubocop --auto-correct
```

## Production

The production image is built by GitHub Actions and pushed to GHCR on
every `v*` tag. To run it behind your own reverse proxy:

```bash
# .env.production has SECRET_KEY_BASE, DATABASE_URL, IMAGE, WEB_PORT, etc.
docker compose -f docker-compose.server.yml --env-file .env.production up -d
```

Pending database migrations run automatically when the `web` or `sidekiq`
container starts (via `bin/docker-entrypoint`, which calls `db:prepare`).
You do not need a separate migrate step on staging or production. Set
`SKIP_DB_MIGRATE=true` on a one-off container if you need to bypass that.

The `web` service exposes Rails on `WEB_PORT` (default 3000); point your
reverse proxy at that.

## CI / CD

- `.github/workflows/ci.yml` — runs on every push to any branch (tags
  excluded) and every PR; runs RuboCop and the full test suite against
  Postgres 18 + Redis 8 services.
- `.github/workflows/release.yml` — triggered by `v*` tags **or manually**
  via the GitHub Actions UI (Actions → Release → Run workflow); builds the
  production image for `linux/amd64` and `linux/arm64` and pushes it to
  `ghcr.io/<owner>/pdxhackerspace-prusa-print-history` with `vX.Y.Z`, `vX.Y`, `vX`, and
  `latest` tags. The manual trigger accepts a `bump` input (`patch` / `minor`
  / `major`, default `patch`) and automatically updates `VERSION`,
  `CHANGELOG.md`, and creates the git tag.

## Versioning

The canonical version lives in `VERSION` (and is also embedded in the
`APP_VERSION` environment variable). Bump it before opening a
`staging → main` release PR — see `.cursor/rules/deployment-rules.mdc`
for the full workflow.

## Project layout

```
app/                  Rails application code
config/               Rails + Sidekiq + Pagy config
docker-compose.*.yml  One file per stack (dev / test / lint / server)
Dockerfile            Production image (multi-stage, slim, non-root)
Dockerfile.dev        Thin dev/test image (bind-mounted source)
Dockerfile.rubocop    Lint image (rubocop + plugins only)
.github/workflows/    CI + release workflows
```
