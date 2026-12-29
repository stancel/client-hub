# CLAUDE.md — client-hub

## Project Overview

**Client Hub** is a **data-first customer intelligence microservice** — a centralized, business-agnostic MariaDB data store that compiles and enriches information from disparate systems (invoicing, marketing, telephony, chat, support, scheduling, web scraping) into a single source of truth. The database schema is the primary product; the REST API is a convenience layer. Both DB-level and API-level integration are valid patterns.

- **App location (dev):** **cloud-cybertron** since 2026-10-16, in
  `/srv/apps/client-hub/` (also `~/docker/client-hub/` there, through
  the `~/docker` → `/srv/apps` link). Cybertron's copy is stopped; see
  "Where the Dev Instance Runs" below.
- **API URL:** on cloud-cybertron http://localhost:8800; from a tailnet
  device http://100.115.75.50:8800
- **Swagger UI:** http://localhost:8800/docs (on cloud-cybertron)
- **OpenAPI Spec:** http://localhost:8800/openapi.json (on cloud-cybertron)
- **Public URL:** None (will be exposed after live integrations are proven)
- **GitHub:** https://github.com/stancel/client-hub
- **Version:** 0.4.0 (single source of truth: `api/VERSION`; FastAPI
  reads it at startup; SDKs stamped via `scripts/generate-sdks.sh`;
  git tagged `vX.Y.Z`)
- **Schema:** 39 tables + 3 views in `clienthub` (3NF; through
  migration 031 — adds `spam_events.peer_ip` and seeds SEO-outreach
  patterns)
- **API:** 37 endpoint paths, 217 tests passing
- **SDKs:** Python, PHP, TypeScript (auto-generated). The TypeScript
  SDK is published to the private npm registry as
  `@bradstancel/clienthub-sdk` on `https://npm.onlinesalessystems.com/`
  (Verdaccio at `~/docker/verdaccio/`); both consumer Next.js sites
  consume it from there at `^0.4.0`.
- **CI/CD:** GitHub Actions — `ci.yml` (lint → test → build → SDK
  gen on push/PR to master), `publish-sdk.yml` (tag-triggered;
  publishes the TypeScript SDK to Verdaccio on every `v*` tag using
  the `NPM_TOKEN` repo secret = brad publisher).
- **Deployment:** one-line installer (`scripts/install.sh`) for new
  VPSes; `scripts/upgrade.sh --yes` for upgrades on a single VPS;
  `scripts/deploy-all-vpses.sh` for one-command rollout across the
  entire fleet (reads `deploy/vpses.txt`); two production VPSes
  healthy on v0.4.0:
  - `client-hub-complete-dental-care.onlinesalessystems.com` (CDC):
    165.245.141.244, SSH host key ED25519
    `SHA256:b+X2zLTaEPF9krgTXN9nGaV+3yFB9bW6W2osBEemKrg` (matched the
    key recorded in the CDC site's CLAUDE.md on 2026-10-27)
  - `client-hub-clever-orchid.onlinesalessystems.com` (Clever Orchid):
    165.245.130.39, SSH host key ED25519
    `SHA256:gNv69G5I280oHLng9n2q7hxiyLcyoNvr0QRIuKIun6Q` (first recorded
    2026-10-27 from cloud-cybertron, the same by hostname and by IP; no
    earlier record existed)
  - If a connection shows a different key, stop and ask Brad.
- **fail2ban (since 2026-10-27, both VPSes):** `scripts/fail2ban-setup.sh`
  (idempotent; `install.sh` runs it after the firewall) enables the
  **sshd jail only**, banning port 22 only: 3 failures in a day → 1-day
  ban, journal backend, nftables. There is no web jail on purpose, because
  the consumer sites' droplets post leads to the API and a ban would drop
  them silently. `[DEFAULT] ignoreip` is written before the package is
  installed. It holds Brad's home and office (`atlprocessfast.dyndns.org`,
  `processfast.dyndns.org`, resolved on the VPS through public resolvers,
  plus the hostnames) and cloud-cybertron (`98.94.193.191`). If
  cloud-cybertron's IP changes, update `STATIC_ALLOW_IPS` in the script
  and re-run it on every VPS
  (`ssh root@<vps> 'bash -s' < scripts/fail2ban-setup.sh`). The live
  firewall is plain nftables (iptables-nft tables plus fail2ban's
  `inet f2b-table`); ufw is not installed on either VPS, although
  `install.sh` sets it up.
- **MariaDB certificate refresh (since 2026-12-29, both VPSes):** port
  3306 (OpsInsights) serves a copy of Caddy's certificate.
  `scripts/refresh-mariadb-tls.sh`, run daily by the
  `client-hub-refresh-mariadb-tls` systemd timer, refreshes it with
  `FLUSH SSL`, without a restart. Install on a VPS with `--install`. It
  fails when under 14 days are left. Look at `systemctl --failed` and
  `journalctl -u client-hub-refresh-mariadb-tls`.
- **Alert for that timer (since 2026-12-29):** `scripts/check-tls-timers.sh`
  runs on cloud-cybertron daily at 08:30 New York time (systemd user timer
  `client-hub-check-tls-timers`) and sends Brad one normal-priority phone
  message if a VPS's timer failed, is off, hasn't run for 36 hours, has a
  certificate with under 14 days left, or can't be reached. It uses its own
  key, `~/.ssh/client-hub-check_ed25519`. On each VPS that key is locked to
  one read-only command and to cloud-cybertron's address. A new VPS in
  `deploy/vpses.txt` needs the refresh timer and the line from
  `--print-authorized-key` in `/root/.ssh/authorized_keys`, or the check
  reports it as unreachable. If cloud-cybertron's address changes, redo that
  line on every VPS.
- **Clever Orchid's VPS has two hostnames.** OpsInsights uses
  `client-hub.cleverorchid.com`, so its `.env` has both, in quotes because
  scripts source the file: `DOMAIN="<main>, client-hub.cleverorchid.com"`.
  Never add a hostname by editing the `Caddyfile`: `upgrade.sh` resets it.
- **Production consumer sites:** Complete Dental Care
  (`completedentalcarecolumbia.com`, source code
  `complete_dental_care_website`) and Clever Orchid
  (`cleverorchid.com`, source code `clever_orchid_website`). Both
  consume `@bradstancel/clienthub-sdk@^0.4.0`. See
  `docs/Cross-Project-Integration.rst` for the canonical integration
  pattern and the consumers register.

### Where the Dev Instance Runs

The dev instance moved from Cybertron to **cloud-cybertron** (the AWS
host built by `~/DevOps-Personal/OpenTofu/pf-aws-platform`) on
2026-10-16, at Brad's request. pf-aws-platform's `laptop.sh
clienthub-move` did the move. It copied the `clienthub` database with
every table's count checked (39 tables, 4,610 rows on both sides) and
stopped Cybertron's API. The production VPSes are unaffected.

- **Run commands on cloud-cybertron** (`ssh cloud-cybertron`). On
  Cybertron, `client-hub-api` is stopped and stays down after a reboot.
- **Database:** the host's own mariadb (`mariadb:3306` on
  `my-main-net`), which also runs there. **Cybertron's mariadb still
  holds the old `clienthub` copy from the move; do not use it.**
- **MCP (`apisix-mysql`):** it reaches the mariadb on the machine whose
  gateway serves the session. In a Claude Code session on cloud-cybertron
  that is the live `clienthub`; in one on Cybertron, the old copy.
- **Code:** cloned from GitHub by pf-aws-platform. A live app is not
  updated automatically. To deploy a change on the host: `cd
  ~/docker/client-hub && git pull && docker compose up -d --build`.
- **`.env`:** the copy on the host is the live one. It was first
  rendered from Parameter Store (`/pf/cloud-cybertron/client-hub/`).
- **Backups:** the host's nightly backup to S3 (02:15 New York time)
  covers this folder and mariadb, `clienthub` included.
- **Back to Cybertron:** `bash ~/laptop.sh clienthub-rollback` on Brad's
  laptop (pf-aws-platform). It does not carry changes made on the host
  back.

### Data Sources That Feed Into Client Hub

| System | What It Provides | Integration Method |
|---|---|---|
| InvoiceNinja | Invoicing, payments, contact updates | Webhook endpoint |
| Chatwoot | SMS/MMS, web chat, messaging | Webhook endpoint |
| SIP/Phone (CTI) | Call logs, caller ID | Phone lookup endpoint |
| Zammad | Support tickets, interactions | Planned |
| Marketing platforms | Leads, campaign attribution | API CRUD |
| Scheduling forms | Bookings, appointments | API CRUD |
| Web scraping / APIs | Data enrichment, verification | API CRUD |
| Manual entry | Staff input | API CRUD / direct SQL |

## Database Infrastructure

Client Hub does **not** run its own database container. It uses the shared MariaDB instance:

| Detail | Value |
|---|---|
| MariaDB project | `~/docker/mariadb/` (on cloud-cybertron, `/srv/apps/mariadb/`) |
| MariaDB version | 12.2.2 |
| Docker DNS | `mariadb:3306` (via `my-main-net`) |
| Host access | `127.0.0.1:3306` on cloud-cybertron (`100.115.75.50:3306` over Tailscale) |
| Database name | `clienthub` |
| MCP tools | `apisix-mysql` (`execute_sql`, `search_objects`) via `~/docker/mysql-mcp-server/` |

### Schema Design Workflow

Use the **mysql-mcp-server** (DBHub) MCP tools for all schema work:
- `execute_sql` — Run DDL/DML queries with transaction support
- `search_objects` — Inspect schemas, tables, columns, indexes

These are available as the `apisix-mysql` MCP server in Claude Code.

## Architecture

### Containers

| Container | Image | Port (host:container) | Purpose |
|---|---|---|---|
| client-hub-api | client-hub-client-hub-api (local build) | 8800:8800 | FastAPI REST API |

The API container runs on `my-main-net` and connects to `mariadb:3306`.

### Key Directories

```
client-hub/
├── api/                                  # FastAPI application (Python 3.12)
│   ├── app/                              # Models, routers, schemas, services, middleware
│   ├── VERSION                           # Single source of truth — read by FastAPI at startup, stamped into SDKs by generate-sdks.sh, mirrored in the vX.Y.Z git tag
│   └── tests/                            # 217 tests across 24 files
├── migrations/                           # 30 production SQL migrations (001-031, excluding 012) + dev seed
│   └── dev/                              # Dev/CI-only seed data (012_seed_test_data.sql)
├── scripts/                              # install.sh, uninstall.sh, bootstrap-migrations.sh,
│                                         # upgrade.sh, deploy-all-vpses.sh,
│                                         # generate-sdks.sh, smoke-test.sh,
│                                         # cleanup-test-data.sh, generate-api-key.sh,
│                                         # backup.sh, setup-opsinsights-tls.sh,
│                                         # refresh-mariadb-tls.sh, check-tls-timers.sh,
│                                         # detect-drift.sh, backfill-schema-tracker.sh
│                                         # (plus per-deploy SQL helpers)
├── deploy/                               # Operational config — vpses.txt is the
│                                         # production fleet host list read by
│                                         # scripts/deploy-all-vpses.sh
├── sdks/                                 # Auto-generated Python, PHP, TypeScript SDKs;
│                                         # TS SDK is published to Verdaccio as
│                                         # @bradstancel/clienthub-sdk by
│                                         # .github/workflows/publish-sdk.yml on tag push
├── docs/                                 # RST documentation (19 files) + handoff prompts
├── upgrades/                             # Pre-upgrade analysis documents
├── .github/                              # CI/CD workflows: ci.yml (lint→test→build→
│                                         # SDK gen on push/PR) + publish-sdk.yml
│                                         # (tag-triggered npm publish to Verdaccio)
├── docker-compose.yml                    # Dev compose, on cloud-cybertron since 2026-10-16 (my-main-net, shared mariadb)
├── docker-compose.bundled.yml            # Production bundled (API + MariaDB + Caddy with TLS)
├── docker-compose.bundled-nodomain.yml   # Production bundled (no TLS)
├── docker-compose.override.yml.example   # OpsInsights cross-DB access example
└── docker-compose.opsinsights.yml        # Per-VPS override written by setup-opsinsights-tls.sh
                                          # (gitignored; only present after OpsInsights setup)
```

## API Endpoints (37 paths)

| Category | Endpoints |
|---|---|
| Health | `GET /api/v1/health` |
| Lookup | `GET /api/v1/lookup/phone/{number}`, `GET /api/v1/lookup/email/{email}` (phone is normalized to E.164 server-side; format-agnostic) |
| Contacts | CRUD + convert + summary + marketing opt-outs + preferences |
| Affiliations | `GET/POST /api/v1/contacts/{uuid}/affiliations`, `PUT/DELETE /api/v1/contacts/{uuid}/affiliations/{affiliation_uuid}` (multi-org junction; primary auto-promotes/demotes) |
| Organizations | CRUD |
| Orders | CRUD + status changes with history |
| Invoices | CRUD + payment recording (auto-balance update) |
| Communications | List, get, create interaction logs |
| Webhooks | `POST /api/v1/webhooks/invoiceninja`, `POST /api/v1/webhooks/chatwoot` |
| Settings | `GET/PUT /api/v1/settings` |
| Admin | `GET/POST /api/v1/admin/sources`, `GET/PUT/DELETE /api/v1/admin/sources/{uuid}`, source-scoped API key CRUD, `GET /api/v1/admin/events` (root-key-only) |
| Spam patterns (public) | `GET /api/v1/spam-patterns` (source-key gated; consumer-site sync) |
| Spam admin (root-key) | `GET/POST /api/v1/admin/spam-patterns`, `PUT/DELETE /api/v1/admin/spam-patterns/{uuid}`, `GET /api/v1/admin/spam-events`, `GET /api/v1/admin/spam-events/stats`, `POST /api/v1/admin/spam-events/{uuid}/mark-false-positive` |
| Marketing sources (public) | `GET /api/v1/marketing-sources` (source-key gated; consumer-site sync of canonical attribution codes — mirrors `/spam-patterns`) |

**Spam-defense framework:** every public-ish endpoint inherits a 5-line spam guard via `app.services.spam_filter_service.spam_check_or_raise`. Patterns are DB-driven (`spam_patterns` table; 69 active patterns after migrations 023, 024, and 031), rejections logged to `spam_events`, sliding-window rate-limit (10 min window) in `spam_rate_log` with per-key thresholds: `email=1`, `email_body_hash=1`, `ip=5`. Soft-signal events (single-phrase grazes below the rejection threshold) are logged as `rejection_reason='soft_signal'` for operator review without rejection. See `docs/Spam-Defense-Pattern.rst` for the inheritance pattern when adding new integrations.

**Canonical client IP capture (v0.4.0+):** any ingest adapter must call `app.services.request_meta.extract_request_meta(request, payload_external_refs=...)` instead of reading `request.client.host` directly. Returns a 3-tuple `(canonical_ip, peer_ip, user_agent)`:

- `canonical_ip` — best-known *visitor* IP. Public-only, used for rate-limit keying and `spam_events.remote_ip`. Precedence: payload `external_refs_json.ip_address` (most-trusted for source-key endpoints — consumer Next.js sites embed the real visitor IP from `CF-Connecting-IP`), then `request.client.host` if public.
- `peer_ip` — raw TCP peer (`request.client.host`), kept even if private/loopback. Forensic only; recorded to `spam_events.peer_ip`. Tells us whether traffic relayed through a consumer-site droplet vs came direct.
- `user_agent` — payload UA → request UA.

Private/loopback/link-local addresses are excluded from `canonical_ip` (so docker bridge IPs and `127.0.0.1` never reach the rate-limit log), but preserved on `peer_ip` for forensics. The `/api/v1/communications` endpoint also pulls the parent contact's stored `external_refs_json.ip_address` as a fallback when the comm payload doesn't carry one — fixes a v0.3.6 defect where consumer-site droplet IPs landed in `remote_ip` because comm payloads omitted `externalRefsJson`.

**NANP area-code validation (v0.4.0+):** `app.services.phone_utils.is_valid_nanp_area_code(area)` checks the 3-digit NPA against a frozenset of every NANP-assigned area code (sourced from NANPA's public registry). The spam filter rejects unassigned NPAs with `rejection_reason='phone_invalid_areacode'`. Catches the v0.3.6 breakthrough case (`+12356895054` — area code 235 isn't assigned) that passed both the digit-count check and the `+235` country-block (the `+1` prefix masks it as domestic).

**Phone-number storage (v0.3.0+):** every phone number in `contact_phones.phone_number` and `org_phones.phone_number` is stored in **E.164** format (`+15558675309`) and protected by a DB-level CHECK constraint. Normalization happens at the API boundary via `app.services.phone_utils.normalize_to_e164`, which is wired into the Pydantic `ContactCreatePhone.number` validator. The `GET /api/v1/lookup/phone/{number}` endpoint normalizes the path parameter the same way, so SIP/CTI callers can pass any common format and resolve to the canonical row. Consumer sites do not need to format phones — submit whatever the form collects.

**Marketing-source attribution:** every contact gets one or more `marketing_sources` codes via the `contact_marketing_sources` junction. `POST /api/v1/contacts` accepts `marketing_sources: list[str]` (explicit codes from the consumer site, always wins); when empty, `app.services.marketing_source_service.derive_codes()` derives from `external_refs_json` (UTM params, then referrer hostname, defaulting to `website`). Junction rows carry `source_detail = "explicit" | "derived" | "derived-backfill"` so analytics can distinguish. Consumer sites pull the canonical code list from `GET /api/v1/marketing-sources` (source-key gated; mirrors `/spam-patterns`).

**Source-discipline rule (v0.3.3+):** every consumer integration must have its own named `sources` row and at least one `api_keys` row attached to it. The seeded `bootstrap` row exists only to bootstrap an empty install — it should be renamed (one-tenant case) or supplemented with named rows (multi-source case) and never used as a runtime identity. `scripts/install.sh` enforces this — `--first-source-code` is required and rejects `bootstrap`. `business_settings` (the singleton describing the business that owns this Client Hub instance) is also populated at install time via `--business-name` (required) plus optional type/timezone/currency/country/phone/email/website flags. See `docs/Sources.rst` for the full contract.

**Consumer-site pattern sync (live since 2026-04-29):** Complete Dental Care and Clever Orchid websites pull their server-side filter blocklists from `GET /api/v1/spam-patterns` at build time (Next.js `prebuild` hook, fail-closed). Operators add/edit patterns once via `POST /api/v1/admin/spam-patterns` and both sites pick up the change on next deploy — Client Hub is the canonical source of truth. See the "Consumer-Site Pattern Sync" section of `docs/Spam-Defense-Pattern.rst` for the reference scaffolding (fetcher script, fallback file, gitignore, npm hooks).

Auth: `X-API-Key` header on all protected routes. Multi-source
model: one root key plus per-source scoped keys. Source attribution
is auto-stamped on contacts and communications via
`first_seen_source_id`.

Contact/Organization/Order create/update accept a free-form
`external_refs_json: dict[str, Any]` field for integration
metadata (scheduler payloads, Eaglesoft IDs, request headers,
UTM parameters). See `docs/Cross-Project-Integration.rst` for the
canonical payload contract.

## Key Commands

Run these on cloud-cybertron, where the dev instance runs.

```bash
# API status
cd ~/docker/client-hub && docker compose ps

# API logs
docker compose logs --tail=50 client-hub-api

# Restart API
docker compose restart client-hub-api

# Rebuild and restart
docker compose down && docker compose build && docker compose up -d

# Connect to database
mariadb -h 127.0.0.1 -P 3306 -u root -p clienthub

# Run tests
cd api && .venv/bin/python -m pytest tests/ -v

# Lint Python
cd api && .venv/bin/ruff check app/ tests/

# Generate SDKs
./scripts/generate-sdks.sh

# Backup database
docker exec mariadb mariadb-dump -u root -p clienthub > backups/dev_$(date +%Y%m%d_%H%M%S).sql

# Restore from backup
docker exec -i mariadb mariadb -u root -p clienthub < backups/FILENAME.sql

# Provision a new production VPS (one-line installer)
curl -fsSL https://raw.githubusercontent.com/stancel/client-hub/master/scripts/install.sh | sudo bash

# Smoke test (post-deploy)
./scripts/smoke-test.sh
```

## Troubleshooting

On cloud-cybertron:

```bash
# Check API container
docker compose ps
docker compose logs --tail=50 client-hub-api

# Check shared MariaDB is running
cd ~/docker/mariadb && docker compose ps

# Test database connectivity
mariadb -h 127.0.0.1 -P 3306 -u root -p -e "USE clienthub; SELECT COUNT(*) FROM contacts;"

# Test API health
curl -s http://localhost:8800/api/v1/health | python3 -m json.tool

# Test authenticated endpoint
curl -s -H "X-API-Key: dev-api-key" http://localhost:8800/api/v1/contacts | python3 -m json.tool

# Check MCP server is available
cd ~/docker/mysql-mcp-server && docker compose ps

# Check disk usage
docker system df -v 2>&1 | grep -E "mariadb|client-hub"

# Full recreate
docker compose down && docker compose build --no-cache && docker compose up -d
```

## Data Model Design Principles

- **Data-first:** The schema is the product. Design DDL first, API second.
- **Business-agnostic:** No business-specific columns; use configurable metadata patterns
- **Third Normal Form (3NF):** Fully normalized, no transitive dependencies
- **Single-tenant:** One database per business — NOT multi-tenant in a single DB
- **Audit trail:** Track all changes with created_at/updated_at/created_by
- **Soft deletes:** Use is_active/deleted_at rather than hard deletes
- **Data provenance:** Track enriched vs. manually entered fields, source, last verified
- **Explicit opt-out flags:** Boolean 1/0 for marketing opt-outs (SMS, email, phone)
- **DB-level intelligence:** Views (`v_contact_summary`, `v_contact_last_order`, `v_events_by_source`) available via SQL

## Key Database Views

- `v_contact_summary` — Holistic intelligence: lifetime value, order stats, communication stats, marketing sources, tags, opt-outs, outstanding balance
- `v_contact_last_order` — Last order details per contact: order number, date, status, total, item types
- `v_events_by_source` — Cross-source event stream for the admin events endpoint, joining contacts/communications/sources with channel and source filters

## Testing (TDD)

Every API endpoint has a corresponding test. Tests hit the real database.

- **217 tests** across 24 test files
- Framework: pytest + httpx + AsyncClient
- Run: `cd api && .venv/bin/python -m pytest tests/ -v`
- Coverage: `pytest --cov=app --cov-report=term-missing`

## SDK Generation

Auto-generated from OpenAPI spec. Regenerate on any API change:

```bash
./scripts/generate-sdks.sh           # All: Python, PHP, TypeScript
./scripts/generate-sdks.sh python    # Just Python
```

## CI/CD Pipeline

GitHub Actions, two workflows:

**`.github/workflows/ci.yml`** (push / PR to master):

1. **Lint** — ruff + rstcheck
2. **Test** — pytest against MariaDB 12 service container
3. **Build** — Docker image
4. **SDK Gen** — Regenerate SDKs (master branch only)

**`.github/workflows/publish-sdk.yml`** (tag push, `v*`):

1. Checkout, set up Node 20 with the private registry as the publish target
2. Install + build (the `prepare` script runs `tsc`)
3. Verify the git tag matches `sdks/typescript/package.json` version
4. `npm publish` to `https://npm.onlinesalessystems.com/` using the `NPM_TOKEN` repo secret (the **brad** publisher token, not consumer)

Tagging `vX.Y.Z` is therefore the single action that ships a new SDK to consumer sites — they pick it up on their next `npm install` per their `^X.Y.Z` pin.
