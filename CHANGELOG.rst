.. _client-hub-changelog:

######################################################################
Client Hub — Changelog
######################################################################

.. _client-hub-changelog-unreleased-tls-alert:

Unreleased — Alert when a certificate timer has a problem
======================================================================

On 2026-12-29, at Brad's request. New ``scripts/check-tls-timers.sh`` runs
daily on cloud-cybertron and sends one phone message if a VPS's certificate
timer failed, is off, hasn't run for 36 hours, has a certificate with under
14 days left, or can't be reached.

- It logs in with a new key of its own, added to root's
  ``authorized_keys`` on both VPSes. The key is limited to one read-only
  command and to cloud-cybertron's address. Tested on both: no other
  command, no terminal, no port forwarding, no SFTP.
- Tested with simulated replies for each case, then for real on both VPSes
  (both fine). The alert itself was only tested as a dry run.
- No check runs while cloud-cybertron is off.

.. _client-hub-changelog-unreleased-ci-fix:

Unreleased — CI runs again, and PyMySQL is pinned
======================================================================

On 2026-12-29, at Brad's request. CI stopped at the migration step with
``mariadb: command not found``, so no test, image build or SDK generation
ran after it. Fixing that uncovered more:

- **PyMySQL is pinned to 1.1.2**, the version on CDC's VPS. It was
  unpinned, and new image builds picked up 1.2.x, which breaks
  ``pool_pre_ping`` with SQLAlchemy 2.0.40: a request on a reused database
  connection fails, and ``/api/v1/health`` alternates between "healthy"
  and "degraded". CDC's running image is not affected. The dev instance
  was (every second request failed) and was rebuilt the same day.
- **Dev seed data loaded nothing.** Contacts and communications need a
  source since migration 015, and 029 drops the unused ``bootstrap`` row.
  ``INSERT IGNORE`` hid the errors. The seed now creates the source, and it
  gained the preference a test expects.
- **CI workflow:** migrations run through ``bootstrap-migrations.sh`` in the
  database container, the tests get the API key some of them hard-code, and
  the SDK job starts the API without ``docker compose``, which needs a
  network that exists only on the dev host. An SDK failure now fails the
  job.

.. _client-hub-changelog-unreleased-tls-refresh:

Unreleased — Daily refresh of MariaDB's certificate
======================================================================

On 2026-12-29, at Brad's request. MariaDB uses a copy of the certificate
Caddy renews, and nothing refreshed the copy. CDC's had been expired since
2026-07-10 (renewed by hand earlier the same day).

- New ``scripts/refresh-mariadb-tls.sh``. It copies a renewed pair in and
  loads it with ``FLUSH SSL``: no restart, and open connections stay up.
  It refuses a pair that doesn't match, is for another hostname or isn't
  trusted, and puts the old pair back if MariaDB doesn't load the new one.
  It fails when the served certificate has under 14 days left.
- ``--install`` adds the ``client-hub-refresh-mariadb-tls`` systemd service
  and daily timer (04:30 UTC, up to 30 minutes later).
- ``setup-opsinsights-tls.sh`` installs the timer as its last step, and
  ``uninstall.sh`` removes it.
- Installed on CDC's VPS, then on Clever Orchid's at 21:43 UTC. Clever
  Orchid's copy had expired on 2026-07-17, and Caddy no longer had a
  certificate for its hostname, ``client-hub.cleverorchid.com``: the block
  added to the tracked ``Caddyfile`` was gone, most likely since the first
  ``upgrade.sh`` reset. Both hostnames are now in that VPS's ``.env``
  (``DOMAIN``), which upgrades keep. Caddy was recreated; an outside probe
  every half second saw no failed request.
- Tested against a throwaway MariaDB 12.2.2: refresh, no change, a
  mismatched key, a wrong hostname, an untrusted certificate, a short-lived
  one and the rollback. The changed setup and uninstall scripts were only
  syntax-checked.

.. _client-hub-changelog-unreleased-fail2ban:

Unreleased — fail2ban on the production VPSes
======================================================================

On 2026-10-27, at Brad's request, both production VPSes run fail2ban.
Neither had it, and each logged over 2,000 failed SSH logins in a day.

- New ``scripts/fail2ban-setup.sh`` (idempotent). It first writes
  ``[DEFAULT] ignoreip``: Brad's home and office DynDNS hostnames,
  resolved on the VPS through public resolvers (it refuses an empty or
  private answer), plus the hostnames themselves and cloud-cybertron
  (``98.94.193.191``). Then it installs the package and enables the
  sshd jail only (3 failures in a day, 1-day ban, port 22 only, journal
  backend, nftables). Last, it checks every jail's ``ignoreip`` and
  stops fail2ban if an entry is missing.
- ``scripts/install.sh`` runs it after the firewall step. A failure
  warns and the install continues.
- Run on both VPSes at about 18:35 UTC. Each check passed: a new SSH
  session from cloud-cybertron, the MariaDB 3306 rules, the three
  containers, and ``/api/v1/health`` (200 locally and publicly). The
  initial bans (31 on CDC, 59 on Clever Orchid) include none of Brad's
  addresses, the OpsInsights hosts or the fleet sites.

.. _client-hub-changelog-unreleased-host-keys:

Unreleased — Production VPS host keys recorded
======================================================================

On 2026-10-27, at Brad's request, ``CLAUDE.md`` lists each production
VPS's IP and SSH host key (ED25519). CDC's matched the key the CDC site
already recorded. Clever Orchid's had no earlier record. It was seen
from cloud-cybertron, the same by hostname and by IP. No code changed.

.. _client-hub-changelog-unreleased-cloud-cybertron:

Unreleased — The dev instance moves to cloud-cybertron
======================================================================

On 2026-10-16 the dev instance moved from Cybertron to cloud-cybertron,
the AWS host built by pf-aws-platform, at Brad's request. pf-aws-platform's
``laptop.sh clienthub-move`` copied the ``clienthub`` database with
every table's count checked (39 tables, 4,610 rows on both sides),
started the API there (health: database connected) and stopped
Cybertron's. No application code changed, and the production VPSes are
unaffected.

- ``CLAUDE.md``: where the dev instance runs and how to reach it
  (``localhost:8800`` on the host, ``100.115.75.50:8800`` over
  Tailscale). Cybertron's mariadb keeps an old ``clienthub`` copy that
  must not be used, and ``apisix-mysql`` reaches the live database only
  from a session on the host. Also covered: deploying a change there,
  backups, and the rollback. Commands now use the host's addresses.

.. _client-hub-changelog-unreleased:

Unreleased — Documentation synchronization
======================================================================

Verified the current repository, local development environment,
private SDK registry, production API VPSes, and both local consumer
repositories. Corrected stale operational documentation without
changing application behavior:

- Project inventory now reflects 30 production migrations through 031,
  217 tests across 24 modules, 69 active spam patterns, and v0.4.0
  production deployments.
- The canonical consumer integration guide now reflects both sites'
  ``@bradstancel/clienthub-sdk@^0.4.0`` pins, their confirmed v0.4.0
  adoption commits, and the required ``externalRefsJson`` metadata on
  every communication write.
- Historical v0.4.0 handoff prompts now record completion rather than
  describing an upcoming release; TODO records the completed consumer
  adoption and retains only verified open operational work.
- Corrected the installer documentation to distinguish required
  ``--business-name`` / non-``bootstrap`` ``--first-source-code``
  arguments from optional source-domain and defaulted source metadata.
- Corrected the earlier v0.4.0 changelog claim that CDC breakthrough
  cleanup had already run. The production cleanup remains explicitly
  pending until it is executed and verified.

.. _client-hub-changelog-v0-4-0:

v0.4.0 — 2026-05-06 — Canonical visitor IP, NANP area-code validation, SEO-pitch hardening
===========================================================================================

Driven by a v0.3.6 production audit on Complete Dental Care
(``client-hub-complete-dental-care.onlinesalessystems.com``) where a
SEO-pitch from "Davis Brown" (``davisseowebexpert@gmail.com``, phone
``+12356895054``, body opening *"Re: Drop Traffic / Hello Good
Morning, ... drop in website  traffic ..."*) made it through to
``contacts`` (id 29) and ``communications`` (id 33). Investigation
surfaced four real defects, all addressed here.

**1. Canonical visitor IP vs. peer IP — proper separation.** The
existing ``spam_events.remote_ip`` recorded the consumer-site
droplet IP (``134.199.195.114``) instead of the real visitor IP
(``106.219.155.100``, India). The visitor IP only landed inside
``contacts.external_refs_json`` — hard to query, hard to filter,
useless for forensics. Migration ``030_spam_events_peer_ip.sql``
adds a new ``peer_ip VARCHAR(45)`` column alongside indexes on
both. ``app/services/request_meta.py::extract_request_meta`` now
returns a 3-tuple ``(canonical_ip, peer_ip, user_agent)`` — the
canonical IP is the best-known *visitor* IP (payload
``external_refs_json.ip_address`` if public, else
``request.client.host`` if public), the peer IP is the raw TCP
peer kept for forensics. Every router call site
(``contacts.py``, ``communications.py``, ``webhooks.py``) was
updated; ``spam_filter_service.IntakePayload`` gained a
``peer_ip`` field; both ``_record_spam_event`` and
``_record_soft_signal`` now write both columns.

**2. /communications endpoint — parent-contact email + IP fallback.**
``CommCreate`` references the parent contact by uuid and carries
no email/phone. Previously the spam check ran with ``email=None``
which (a) zeroed out a strong signal (the same email had just
been flagged on the contact create) and (b) left
``submitted_email = NULL`` on the ``spam_events`` row. The endpoint
now looks up the parent contact's primary email and uses it as the
intake email. It also pulls the parent's
``external_refs_json.ip_address`` as a fallback for ``remote_ip``,
so consumer sites that haven't yet adopted the v0.4.0 SDK contract
(which adds ``CommCreate.external_refs_json``) still produce
correct IP forensics.

**3. NANP area-code validation.** ``+12356895054`` passed the
existing 10-digit count check and the ``+235`` country-block
substring (the leading ``+1`` makes it look domestic). New
``app/services/phone_utils.py::is_valid_nanp_area_code`` checks
the 3-digit NPA against a frozenset of every assigned NANP area
code (sourced from `https://nationalnanpa.com/reports/reports_npa.html
<https://nationalnanpa.com/reports/reports_npa.html>`_). A new
``phone_invalid_areacode`` rule in ``evaluate_intake`` rejects
unassigned NPAs and writes a ``spam_events`` row with the matched
area code in ``matched_pattern_text`` for analytics. Refresh the
list annually as NANPA assigns new codes.

**4. New SEO-outreach patterns —**
``031_seed_seo_spam_patterns.sql``. Adds 5 email-substring
patterns (``seowebexpert``, ``webexpert``, ``webexpertsolution``,
``seoanalyst``, ``seospecialist``) and 7 whitespace-tolerant
phrase regexes covering the Davis Brown body shape (*"drop in
website traffic"*, *"errors and the solutions"*, *"improve the
performance and traffic"*, *"correspond to a drop in"*, etc.).
The whitespace tolerance (``\\s+`` instead of literal space) is
deliberate — the original phrase pattern from migration 023 was
defeated by a double-space in the breakthrough body.

**Tests.** ``api/tests/test_spam_filter_nanp.py`` (new) covers
the helper functions and the end-to-end NANP rejection path.
``api/tests/test_communications_parent_lookup.py`` (new) covers
the parent-contact email + IP fallback behavior.
``api/tests/test_spam_filter.py`` extended with two cases that
re-run the Davis Brown email and body against the live filter.
``api/tests/test_spam_ip_capture.py`` updated for the new 3-tuple
``extract_request_meta`` contract; new cases assert ``peer_ip``
is preserved separately even when the peer is a private/loopback
address.

**Schema cutover.** Existing ``spam_events`` rows have
``peer_ip = NULL`` because old data cannot be reliably split into
canonical-vs-peer. New writes (post-migration) populate both
columns. Documented in ``docs/Spam-Defense-Pattern.rst``.

**SDK contract.** ``CommCreate`` already exposed
``external_refs_json``; the consumer Next.js sites simply weren't
sending it on their ``/communications`` calls. Two new handoff
prompts under ``docs/handoffs/`` instruct the CDC and Clever
Orchid sessions to update ``logConversion`` and
``appendCommunication`` to embed ``externalRefsJson`` (with
``ip_address`` and ``user_agent``) on the comm call too. Adoption
on each consumer's own schedule.

**Pending post-deploy cleanup.** The original Davis Brown CDC
breakthrough still needs a separately verified one-off operational SQL
run: soft-delete ``contacts.id=29``, retain ``communications.id=33``
and its body for pattern-tuning forensics, then insert a backdated
``spam_events`` audit row. This is intentionally tracked unchecked in
``TODO.rst`` until the production operation is completed and verified.

.. _client-hub-changelog-v0-3-6:

v0.3.6 — 2026-05-05 — Typed LookupResponse, canonical consumer module, deploy orchestrator
==========================================================================================

Three coordinated improvements driven by feedback from the v0.3.5
production cutovers at Complete Dental Care (commit ``0b46c9e``) and
Clever Orchid (commit ``6524034``).

**Typed lookup response** (closes the ``Promise<any>`` defect both
consumer sites flagged). New ``api/app/schemas/lookup.py`` adds
``LookupResponse`` (``matches: list[LookupMatch], count: int``) plus
nested ``LookupMatch{Phone,Email,Order,Communication,ChannelPref}``
models. ``api/app/routers/lookup.py`` now declares
``response_model=LookupResponse`` on both the email and phone
routes. The OpenAPI spec now references
``#/components/schemas/LookupResponse`` for the 200 responses, and
the regenerated TypeScript SDK exposes
``Promise<LookupResponse>`` instead of ``Promise<any>`` —
consumer-side ``as { matches?: ... }`` cast workarounds can be
deleted.

**Canonical consumer-site reference module.** A live audit of both
consumer sites' ``lib/client-hub.ts`` (read directly from
``/home/brad/Sites/complete-dental-care-nextjs`` and
``/home/brad/Sites/clever-orchid-website``) confirmed the public
surface is identical across both, but each had small quality gaps
the other had solved: CDC parsed ``ResponseError`` bodies, carried
extended UTM fields (``gclid``, ``fbclid``, ``landing_page``,
``captured_at``), and stripped trailing slashes from
``CLIENTHUB_URL``; CO had a lazier ``apiKey: () => …`` Configuration
and a cached ``getClients()`` so SDK clients aren't reallocated per
call. ``docs/Cross-Project-Integration.rst`` now embeds a
"best-of-both" canonical reference module that adopts every one of
those patterns. The handoff prompts that ship for v0.3.6 spell out
the per-site gap list each site needs to close to converge on the
canonical.

**Multi-VPS deploy orchestrator.** New
``scripts/deploy-all-vpses.sh`` reads ``deploy/vpses.txt`` and rolls
``./scripts/upgrade.sh --yes`` against every VPS sequentially,
verifying each via the public ``/api/v1/health`` and OpenAPI
version before continuing. Aborts on the first failure so remaining
VPSes are left untouched. Replaces the
"SSH into each VPS by hand" pattern we used through v0.3.5.
``deploy/vpses.txt`` is the single source of truth for which VPSes
constitute the production fleet — add a host on a new line and the
next release picks it up.

**SDK README cancellation/timeout docs.** The curated SDK README
(written by the heredoc in ``scripts/generate-sdks.sh``) gained a
"Timeouts and cancellation" section documenting the
``initOverrides`` pattern. Both consumer-site Claude sessions had
to reverse-engineer this from the SDK runtime source on their
v0.3.5 cutovers — the doc now codifies it.

**Verification:** all 180 existing tests pass with the new
``response_model=LookupResponse`` declaration. ruff + rstcheck
clean. SDK regenerated against the updated spec; OpenAPI
``info.version`` reports ``0.3.6``. Pre-flight read of CDC's
production database confirmed v0.3.5 SDK ingestion landed a
properly-shaped row end-to-end (synthetic test contact
``ZZ-Verification`` written via ``POST /api/v1/contacts``,
verified in the DB, and cleaned up — no residue).

.. _client-hub-changelog-v0-3-5:

v0.3.5 — 2026-05-05 — Publish TypeScript SDK to private npm registry
======================================================================

Stand up an automated release pipeline so the Client Hub TypeScript
SDK is consumable as a real npm package from the private Verdaccio
registry, instead of requiring consumers to vendor a copy of the
``sdks/typescript/`` directory or run ``npm pack`` manually.

**Background.** v0.3.4 regenerated the SDKs with proper ``date`` types,
but the generated ``sdks/typescript/package.json`` had ``name:
"clienthub"`` and a placeholder ``repository.url``
(``GIT_USER_ID/GIT_REPO_ID.git``), and the auto-generated README told
consumers to run ``npm install clienthub@0.3.4 --save`` — which 404s
because the package was never published anywhere. The two consumer
sites (Complete Dental Care, Clever Orchid) already authenticate
against ``https://npm.onlinesalessystems.com/`` for
``@bradstancel/website-scheduler``; reusing the same registry +
``.npmrc`` pattern for the SDK is zero-friction for them and matches
existing infrastructure.

**``scripts/generate-sdks.sh`` post-process for the TypeScript SDK.**
After ``openapi-generator-cli`` writes the stock output, the script
now uses ``jq`` to override package.json with publish-ready
metadata:

- ``name``: ``@bradstancel/clienthub-sdk``
- ``description``: real one-liner instead of "OpenAPI client for
  clienthub"
- ``author``: ``Brad Stancel <brad@processfast.com>``
- ``license``: ``UNLICENSED``
- ``repository.url``: ``git+ssh://git@github.com/stancel/client-hub.git``
- ``homepage``: ``https://github.com/stancel/client-hub#readme``
- ``publishConfig``: ``{ registry:
  https://npm.onlinesalessystems.com/, access: restricted }`` —
  matches ``@bradstancel/website-scheduler``
- ``files``: ``["dist", "README.md"]`` — only ship compiled output
  and readme, not raw ``src/`` or ``tsconfig.*.json``
- ``scripts.prepublishOnly``: ``npm run build`` — guard against
  publishing without a fresh compile

The post-process also **removes** the auto-generated ``.npmignore``
(which was excluding ``README.md``, so previously the published
tarball would have shipped with no readme) and **replaces** the
auto-generated ``README.md`` with a curated version that documents
the actual private-registry install path — the ``.npmrc`` setup,
``NPM_TOKEN`` env var, ``npm install @bradstancel/clienthub-sdk``,
quick-start example, versioning policy, and a pointer back to the
Client Hub project.

**Pre-flight verified.** ``npm pack --dry-run`` from the regenerated
``sdks/typescript`` produces ``bradstancel-clienthub-sdk-0.3.5.tgz``
(36.2 kB compressed, 202 files) containing exactly ``dist/`` (built
output) + ``package.json`` + ``README.md``. Raw TS source,
tsconfigs, and openapi-generator metadata are correctly excluded.

**``.github/workflows/publish-sdk.yml`` (new).** Tag-triggered (``v*``)
workflow modeled on ``@bradstancel/website-scheduler``'s
``publish.yml``. Checks out, sets up Node 20 with the private
registry as the publish target, installs, builds, verifies the git
tag matches ``package.json`` version, then ``npm publish`` with
``NODE_AUTH_TOKEN`` from the ``NPM_TOKEN`` repository secret. Runs
in parallel with the existing ``ci.yml`` push-to-master jobs (which
do not publish).

**Operator step (one-time).** ``NPM_TOKEN`` must be configured as a
GitHub Actions secret on the ``stancel/client-hub`` repository
before the first tag push — the ``brad`` publisher token (per
``~/docker/verdaccio/CLAUDE.md``'s scope policy: ``@bradstancel/*``
publish is gated on the ``brad`` user, not ``consumer``).

**Why publish v0.3.5 as the first release rather than backfilling
v0.3.4.** Cleaner — Verdaccio gets only versions cut after the
pipeline existed, no ambiguity about provenance. v0.3.4 remains the
last "vendor-only" release; consumer sites that need it can still
clone the v0.3.4 tag.

**Tests:** all 180 existing tests pass; ruff + rstcheck clean. No
runtime behavior changes — this is purely a packaging/distribution
change.

.. _client-hub-changelog-v0-3-4:

v0.3.4 — 2026-05-05 — ORM date type alignment
======================================================================

Fix a long-standing drift between the SQLAlchemy ORM models and the
actual MariaDB schema for the four date-only columns. The DDL has
always declared ``DATE`` (see migrations 008 and 009), but the
ORM models declared them as ``Mapped[str]`` / ``String(10)``,
which led readers (and EER-export tools) to believe the storage
type was ``VARCHAR(10)``. MariaDB has been silently coercing the
``YYYY-MM-DD`` strings the ORM handed it because they were valid
date literals, so no data is affected — this is a typing fix only.

**Models now match the live DDL.** The five affected columns are
typed as ``Mapped[date] = mapped_column(Date, ...)``:

- ``orders.order_date`` (``api/app/models/order.py``)
- ``orders.due_date``
- ``invoices.invoice_date`` (``api/app/models/invoice.py``)
- ``invoices.due_date``
- ``payments.payment_date``

**Pydantic request bodies and response schemas updated to match.**
``OrderCreate.order_date`` / ``due_date``, ``InvoiceCreate.invoice_date``
/ ``due_date``, ``PaymentCreate.payment_date``,
``RecentOrderOut.order_date``, and ``ContactSummary.last_order_date``
now declare ``date`` (and ``date | None`` where appropriate) instead
of ``str``. OpenAPI now reports ``"format": "date"`` on these fields,
which propagates into the regenerated SDK types.

**Wire format unchanged.** Pydantic v2 still accepts ISO date
strings on input and serializes ``date`` objects as ISO strings on
output, so existing API consumers see no breaking change. Strictly
malformed strings (e.g. ``"not-a-date"``) are now rejected at the
Pydantic boundary instead of being silently passed to MariaDB.

**Webhook payment-date construction.** The InvoiceNinja webhook
that records payments now passes ``datetime.now(timezone.utc).date()``
to the SQLAlchemy ``Date`` column instead of a pre-formatted string.

**Tests:** all 180 existing tests pass unchanged — they were already
sending ISO date strings, which Pydantic v2 coerces to ``date``
objects.

.. _client-hub-changelog-v0-3-3:

v0.3.3 — 2026-05-01 — Source discipline + business_settings + data-model docs
=============================================================================

Closes the remaining Phase 16 follow-ups so future installs can never
reproduce the gaps that v0.3.1 / v0.3.2 fixed by hand on the existing
VPSes.

**Source discipline encoded in the installer.**
``scripts/install.sh`` now rejects ``--first-source-code=bootstrap``
and requires a per-business slug — an install that doesn't supply
one fails with a pointed error pointing at ``docs/Sources.rst``. New
flags ``--first-source-domain`` and ``--first-source-type`` plumb
the consumer-site domain and integration kind into the source row
at create time so the marketing-source derivation can use them
authoritatively. The install-generated API key is attached to the
named source, never to ``bootstrap`` — so future installs produce
the CDC-shaped state, not the CO-shaped state.

**business_settings populated at install time.**
``scripts/install.sh`` gained ``--business-name`` (required) plus
``--business-type``, ``--business-timezone``, ``--business-currency``,
``--business-country``, ``--business-phone``, ``--business-email``,
and ``--business-website``. The interactive prompts collect the same
values; non-interactive installs supply them via flags. The
singleton row is INSERTed via a Python-built parameterized SQL
literal so values containing quotes or specials are escaped
correctly. An empty ``business_settings`` table on a running install
is now treated as a deployment defect — pre-v0.3.3 instances are
seeded retroactively (see below).

**Per-VPS business_settings seed scripts.**
``scripts/seed-business-settings-cdc.sql`` and
``scripts/seed-business-settings-clever-orchid.sql`` carry the
actual production values (business name, type, timezone, currency,
country, website) committed for audit. Both INSERTs are guarded by
``WHERE NOT EXISTS (SELECT 1 FROM business_settings)`` so re-runs
are no-ops once the row is in place.

**``docs/data-model.rst`` brought fully current.** Six previously
undocumented tables and one view now have first-class purpose +
column documentation:

- ``sources`` — promoted from "lookup" classification to its own
  identity / auth section. Full column detail; FK targets listed;
  the discipline rule referenced.
- ``api_keys`` — auth flow, rotation pattern, ``key_prefix`` /
  ``key_value`` / ``revoked_at`` semantics.
- ``spam_patterns`` / ``spam_events`` / ``spam_rate_log`` — full
  spam-defense triad documented with column-level detail, the
  ``rejection_reason='soft_signal'`` v0.3.0 addition, the
  ``user_agent`` column from migration 025, and the
  ``DATETIME(6)`` precision change from migration 026.
- ``v_events_by_source`` — cross-source event-stream view used by
  ``GET /api/v1/admin/events``.
- ``_schema_migrations`` — migration runner state; explicitly
  flagged as the source of truth for fleet-readiness drift queries.

Existing sections updated for drift: ``contacts.first_seen_source_id``
(migration 015), ``communications.source_id`` (migration 015),
``contact_phones`` / ``org_phones`` E.164 contract (migration 027),
``contact_marketing_sources.source_detail`` semantics (v0.3.0), the
lookup-tables list (added ``social_media_organic`` / ``repeat`` /
``seniority_levels``; removed ``sources`` from the lookup
classification). Total at the bottom is now accurately **39 tables
+ 3 views (as of migration 029).**

**``docs/Sources.rst`` (new).** First-class document for the
sources / api_keys contract: the discipline rule and why it
matters (auditability, per-integration scoping, key rotation,
offboarding, fleet readiness), the bootstrap row's intended
lifecycle (rename or supplement, never run on), what the v0.3.3
installer enforces, the rotation procedure, and the multi-source
example pattern.

**Test suite:** 180 tests, all green; ruff + rstcheck clean. SDKs
regenerated at 0.3.3.



The ``sources`` table's seeded ``bootstrap`` row carries the
description "Initial source created by the installer. Rename or
create additional sources as needed." The current installs landed
in two different states relative to that guidance:

- **Complete Dental Care** correctly created ``complete_dental_care_website``
  alongside, and the install-generated API key was attached to that
  row. ``bootstrap`` was left behind unused (0 api_keys, 0 contacts,
  0 communications) — a vestige.
- **Clever Orchid** never created a properly-named source. The
  install-generated key stayed attached to ``bootstrap``, and every
  contact / communication / spam event on that VPS was attributed
  to it. ``bootstrap`` was effectively the consumer site.

Two artifacts close the gap:

- ``migrations/029_drop_orphaned_bootstrap_source.sql`` — DELETEs
  ``bootstrap`` rows that have **no inbound FK reference at all**
  (api_keys, contacts, communications, spam_events, spam_rate_log).
  Idempotent and fleet-safe — a CO-shaped install is left untouched
  because its ``bootstrap`` row still has dependents; a CDC-shaped
  install gets the orphan removed.
- ``scripts/rename-bootstrap-source.sql`` — parameterized one-shot
  template for renaming an *active* ``bootstrap`` row in place
  (id stays the same so all FKs survive). The actual values used
  for Clever Orchid live in
  ``scripts/rename-bootstrap-clever-orchid.sql`` for audit. After
  the rename, CO's source row is ``clever_orchid_website``
  (``Clever Orchid Website``, ``website``,
  ``cleverorchid.com``).

Why no automatic rename in migration 029: the new code / name /
domain are per-install values. A migration that hardcoded "if
bootstrap is the only source, rename it to X" would mis-fire on
any future VPS where X isn't the right name.

Going forward, ``scripts/install.sh`` should be updated to create
the properly-named source from day one (operator supplies code,
name, domain via flags) so the rename script is only needed for
the historical fix on existing instances. Filed in TODO.



Two small follow-ups to v0.3.0, shipped as a patch release:

**``sources.domain`` was always NULL on both VPSes.** The column has
existed since migration 014 but was never populated. Without it the
marketing-source derivation has to fall back to a heuristic
("any non-search/social hostname is ``website``") instead of
authoritatively classifying same-domain referrers. Migration 028
(``028_sources_domain_backfill.sql``) sets ``domain`` per
``sources.code`` — ``completedentalcarecolumbia.com`` for the CDC
row, ``cleverorchid.com`` for the CO row. The migration is keyed on
``code`` and gated on ``domain IS NULL`` so each VPS only touches its
own row, re-runs are no-ops, and a future client site is added by
appending its own ``UPDATE`` in the next migration.

**Three prod-pollution test contacts removed.** Brad's post-deploy
verification on CDC ("Checking to make sure this works after fix I
put in place.") and two pytest-era seed entries on Clever Orchid
("Mary T TEST-FROM-CLAUDE-S5" and "Repeat", with body markers
``TEST FROM CLAUDE`` and ``Identical body for compound rate-limit
test``) were left in primary tables during the v0.1.0 → v0.3.0
iteration. ``scripts/cleanup-prod-test-pollution.sql`` selects them
by **communication-body marker** (not name, so a real customer who
shares a first name with one of these is never at risk), previews the
match set, then cascade-deletes through orders / invoices / payments
/ communications / all contact-detail tables / finally the contact
row itself. Idempotent — re-running on a clean instance is a no-op.



Two issues Steven flagged after v0.2.0 went out:

**Phone numbers were free-form (VARCHAR with no validation).** Prod
data was a mix of raw 10-digit, hyphenated, and parenthesized
formats. ``GET /api/v1/lookup/phone/{number}`` does literal string
equality, so the upcoming SIP/CTI integration would have failed any
time the caller's E.164 didn't byte-match the stored format.

- ``api/app/services/phone_utils.py`` (new): ``normalize_to_e164()``
  helper that accepts every common US input shape (10 digits with or
  without formatting; 11-digit with leading ``1``; already-E.164) and
  returns canonical ``+15558675309``. Raises
  ``PhoneNormalizationError`` on garbage. 28 unit tests covering
  every realistic input variant including the actual prod values.
- ``api/app/schemas/contact.py``: a Pydantic ``field_validator`` on
  ``ContactCreatePhone.number`` calls the normalizer in flight, so
  consumer sites need not change anything — they keep submitting
  whatever format the form collects, the API normalizes server-side.
- ``api/app/services/lookup_service.py``: the lookup endpoint
  normalizes its path parameter the same way before query, so a SIP
  query of ``8035551212`` now matches a stored ``+18035551212``.
  Format-agnostic lookups verified via 4 new parametrized tests.
- ``migrations/027_phone_e164_normalization.sql``: backfills every
  existing ``contact_phones.phone_number`` and
  ``org_phones.phone_number`` row to E.164 using a CASE expression
  over ``REGEXP_REPLACE``, then adds a CHECK constraint
  (``^\\+[0-9]{10,15}$``) at the DB layer as defense-in-depth so any
  future direct-DB writer can't pollute the column.

**``contact_marketing_sources`` junction was always empty.** The
schema and API contract had supported ``marketing_sources: list[str]``
on ``POST /contacts`` since v0.1.0, but no consumer site was sending
it and there was no fallback derivation. Both prod instances had 0
junction rows despite 22 contacts.

- ``api/app/services/marketing_source_service.py`` (new):
  ``derive_codes(external_refs_json) → list[code]`` that maps UTM
  params + referrer hostname to a code from the seeded lookup table.
  Conservative defaulting to ``"website"`` when no signal is present
  (the SEO-traffic case). ``attach_codes(...)`` writes the junction
  with ``source_detail`` of ``"explicit"`` (consumer-site supplied)
  or ``"derived"`` (auto-attributed) so the two are distinguishable
  in analytics. ``list_active_marketing_sources(...)`` powers the
  new public endpoint.
- ``api/app/services/contact_service.py::create_contact``: when the
  payload's ``marketing_sources`` is empty, derivation runs
  automatically. Explicit lists always win.
- ``api/app/routers/marketing_sources.py`` (new): exposes
  ``GET /api/v1/marketing-sources`` (source-key gated, mirrors the
  ``/spam-patterns`` pattern) so consumer sites pull canonical
  codes at build time rather than hardcoding.
- ``scripts/backfill-marketing-sources.sql``: idempotent one-shot
  for existing contacts. Pure SQL (no Python deps) so it runs from
  any mariadb client. Tagged ``source_detail='derived-backfill'`` so
  retroactive attribution is distinguishable from in-flight.
- 17 new tests in ``api/tests/test_marketing_source_derivation.py``
  covering pure derivation logic + end-to-end through POST/GET +
  the public listing endpoint.

**Knowledge-transfer prompts** for the two consumer sites that feed
this Client Hub today, in ``docs/handoffs/cdc-v0.3.0.md`` and
``docs/handoffs/clever-orchid-v0.3.0.md``. Both confirm the sites
need no changes today (the API derives ``website`` for current
SEO-only traffic) and document the future-work checklist for when
paid ads / email outreach launch (first-touch UTM capture in a
30-day cookie, forwarded as ``external_refs_json.extra.utm_*``).

**Test suite:** 180 tests, all passing (was 125 in v0.2.0; net +55
covering phone normalization + marketing derivation). Ruff +
rstcheck clean.

.. _client-hub-changelog-v0-2-0:

v0.2.0 — 2026-05-01 — Spam-Defense Hardening + Versioning Foundations
======================================================================

First versioned release. Going forward, every change set on master is
tagged with a ``vX.Y.Z`` git tag and recorded under a matching heading
here. Single source of truth lives in ``api/VERSION``; FastAPI reads
it at startup, ``scripts/generate-sdks.sh`` stamps it into the Python
and TypeScript SDK packages, and ``vX.Y.Z`` git tags pin release
points for production deployments.

Spam-Defense Hardening: IP plumbing, pattern misses, audit gaps
----------------------------------------------------------------------

Post-mortem on a real Hoff & Mazor cold-pitch that slipped through
every layer (consumer-site honeypot, Cloudflare Turnstile, Client Hub
spam filter) on Complete Dental Care prod (2026-04-30 09:46). Two
distinct bugs and one design gap were addressed.

**Bug A — Wrong IP source.** ``request.client.host`` was the docker
bridge peer (``172.18.0.4``) at every spam-filter callsite. Caddy
sets X-Forwarded-For by default, but uvicorn's
``--forwarded-allow-ips=127.0.0.1`` default rejected it as
untrusted. ``spam_rate_log.key_value`` and ``spam_events.remote_ip``
were therefore both useless for IP forensics on both production
VPSes.

- **api/Dockerfile** — uvicorn now launches with
  ``--proxy-headers --forwarded-allow-ips '*'``. Caddy is the only
  ingress in every supported topology.
- **Caddyfile** — explicit ``header_up X-Real-IP /
  X-Forwarded-For / X-Forwarded-Proto`` so the trust chain is
  visible at the proxy layer too.
- **api/app/services/request_meta.py** — new
  ``extract_request_meta(request, payload_external_refs=...)``
  helper. Precedence: payload ``external_refs_json.ip_address``
  (when public) > ``request.client.host`` (when public) > None.
  Private/loopback/link-local addresses are rejected at every
  layer, so docker bridge IPs and ``127.0.0.1`` never reach the
  audit log.
- **All ingest callsites updated:** ``api/app/routers/contacts.py``,
  ``api/app/routers/communications.py``,
  ``api/app/routers/webhooks.py``. ``CommCreate`` schema now
  carries an optional ``external_refs_json`` field for the same
  consumer-site IP/UA contract used by ``ContactCreate``.

**Bug B — Pattern miss on B2B cold pitches.** The Hoff & Mazor body
matched zero phrase patterns: it said "We help businesses" (not
"I"), "10-minute chat" (not 15/30), "Best regards" (not
"Thanks & Best Regards"), "Open to a quick chat" (not "schedule a"),
and the email domain ``hoffandmazoor.com`` was not in any
``email_substring`` rule. Migration **024** (``024_spam_patterns_b2b_pitch.sql``)
adds 18 patterns hand-checked against that exact body — 12
phrase_regex + 6 email_substring — broad enough to catch the next
variant of the same pitch with the existing
``PHRASE_MATCHES_REQUIRED_FOR_REJECTION = 2`` threshold (we get
≥ 3 hits on the captured body now).

**Gap C — IP rate-limit was decorative.** The rate-log wrote
``ip`` rows but ``_is_rate_limited`` only checked ``email`` and
``email_body_hash`` keys. The IP key was unused. Now both writes
and reads cover all three keys, with per-key thresholds in
``RATE_LIMIT_THRESHOLDS``: ``email=1``, ``email_body_hash=1``,
``ip=5`` (loose enough to allow legitimate office NAT bursts).
Migration **026** (``026_spam_rate_log_microsecond_precision.sql``)
bumps ``occurred_at`` to ``DATETIME(6)`` so same-second submissions
no longer collide on the ``(key_type, key_value, occurred_at)``
PK and silently disappear via INSERT IGNORE.

**Migration 025 (``025_spam_log_meta.sql``)** — adds
``source_id`` and ``user_agent`` to ``spam_rate_log`` (per-source
rate-limit scoping in future, plus forensics) and ``user_agent``
to ``spam_events``. The SpamEvent ORM model gains the matching
``user_agent`` column.

**Soft-signal audit path.** When ``evaluate_intake`` returns clean
but at least one phrase pattern grazed (below the rejection
threshold), a ``spam_events`` row is now written with
``rejection_reason='soft_signal'``. The submission goes through
but operators have a queue to review near-misses. ``evaluate_intake``
now returns a ``(verdict, soft_signal_match)`` tuple.

**Backfill script — ``scripts/backfill-spam-rate-log-ip.sql``.**
Idempotent SQL to overwrite docker-bridge IP key_values
(``172.16.x``-``172.31.x``, ``10.x``, ``192.168.x``, ``127.0.0.1``)
with the contemporaneous contact's ``external_refs_json.ip_address``
when the timestamps match within ±2 seconds. Unmatched private-IP
rows are prefixed ``unresolved:`` so the rate-limiter can never
false-match them. Run once on each VPS after redeploying the API.

**Tests — ``api/tests/test_spam_ip_capture.py`` (10 cases).**
Unit tests for ``_is_public_ip`` and ``extract_request_meta``
precedence, plus end-to-end tests covering payload-IP capture into
``spam_rate_log``, private-IP rejection, IP-rate-limit bursts, and
a verbatim Hoff & Mazor body replay that now produces HTTP 422 +
a ``phrase_combo`` event with the correct ``remote_ip``. Full
suite: **125 tests, all passing** (was 114; 11 net new).

**Docs.** New ``IP Capture & Trust Model`` and ``Soft-Signal
Audit Log`` sections in ``docs/Spam-Defense-Pattern.rst``;
``Rate Limit Semantics`` rewritten to cover all three keys and
microsecond precision.

**Rollout** — local dev applied; production redeploy on CDC + CO
will use ``./scripts/upgrade.sh`` followed by the backfill SQL.
SDKs regenerated to expose the ``CommCreate.external_refs_json``
field publicly.

.. _client-hub-changelog-2026-04-29:

2026-04-29 — Spam-Defense Framework (API-level)
==========================================================================

Defense-in-depth spam filter at the Client Hub API ingestion layer.
Three sites (Complete Dental Care, Clever Orchid, this Client Hub
itself) now share the same canonical pattern library, with Client
Hub as the single source of truth that consumer sites pull from.

**Mode:** hard reject (HTTP 422) at ingestion, with every rejection
logged to a dedicated ``spam_events`` table for analytics + ETL.
Primary entity tables (``contacts``, ``communications``, ``orders``,
etc.) stay clean — no ``is_spam`` columns to filter against, no FK
pollution risk. Attack history is fully preserved and queryable.

**Migration 023 (``spam_patterns_and_events.sql``):**

- ``spam_patterns`` — operator-managed pattern library. Five
  ``pattern_kind`` values: ``email_substring``, ``full_email_block``,
  ``url_regex``, ``phrase_regex``, ``phone_country_block``.
  Per-pattern ``hit_count``, ``last_hit_at``, ``false_positive_count``
  for built-in analytics.
- ``spam_events`` — every rejection with denormalized
  ``matched_pattern_text`` (survives pattern deletion),
  ``rejection_reason``, redacted ``payload_json``, ``remote_ip``,
  ``submitted_email/phone/body_hash``, ``endpoint``,
  ``integration_kind``, ``occurred_at``, ``was_false_positive``.
- ``spam_rate_log`` — sliding-window rate-limit state (10-min
  window). Multi-worker safe via DB; no Redis dependency added.
- Seeded 39 default patterns from the consumer-site filter lists
  (the same regex/substring families that catch the SEO outreach
  mills, Calendly lead-gen pitches, foreign country-code phones).

**API surface (``/api/v1`` — 36 paths now, was 30):**

- ``GET /spam-patterns`` — source-key gated; consumer sites fetch
  this at build time to keep their server-side filter in sync with
  Client Hub's canonical list. One source of truth fans out to
  every Web Factory site on next deploy.
- ``GET/POST/PUT/DELETE /admin/spam-patterns`` — root-key, full
  pattern CRUD with metadata visibility.
- ``GET /admin/spam-events`` — root-key, paginated rejection log
  with filters by endpoint / integration_kind / rejection_reason /
  submitted_email / was_false_positive.
- ``GET /admin/spam-events/stats`` — root-key, attack analytics
  (hits per endpoint, hits per pattern with false-positive rates,
  top attacker IPs).
- ``POST /admin/spam-events/{uuid}/mark-false-positive`` —
  root-key, marks an event as a false positive and bumps the
  matched pattern's ``false_positive_count``.

**Reusable inheritance pattern:**

Every protected endpoint declares an integration adapter
(``_extract_intake(body, request)``) plus a one-line
``await spam_check_or_raise(...)`` call before the DB write. New
integrations (Zammad, marketing platforms, scheduling, scraping)
plug in with five lines of glue and inherit all current and future
spam patterns + rate limiting + observability automatically.

**Wired in this release:**

- ``POST /api/v1/contacts`` — web_form integration_kind
- ``POST /api/v1/communications`` — web_form integration_kind
- ``POST /api/v1/webhooks/chatwoot`` — webhook integration_kind
  (public-facing widget surface)

**Code:**

- New ``app/models/spam.py`` — SQLAlchemy models for
  ``SpamPattern``, ``SpamEvent``. ``spam_rate_log`` accessed via
  raw SQL for hot-path performance.
- New ``app/schemas/spam.py`` — Pydantic shapes for public read,
  admin CRUD, event list, stats payload.
- New ``app/services/spam_filter_service.py`` — the engine.
  ``IntakePayload``, ``SpamVerdict``, ``spam_check_or_raise``,
  pattern/event admin helpers. Validates regex on pattern create.
  Phone digit-count check (US-only, exactly 10 digits or 11
  starting with 1) is framework-level, not pattern-driven.
- New ``app/routers/spam.py`` — public + admin routers, registered
  in ``app/main.py``.
- ``contacts.py`` / ``communications.py`` / ``webhooks.py`` —
  thin adapters and one-line guard calls.

**Tests:** 13 new tests in ``tests/test_spam_filter.py``
(public read auth, admin pattern CRUD with regex validation,
rejection paths via ``POST /contacts`` for each pattern kind,
clean-payload acceptance, event listing/stats, false-positive
mark-and-counter-bump). 114 tests total (was 101). Pytest +
ruff + rstcheck all clean.

**Test-isolation fix:** ``tests/conftest.py`` now includes a
session-scope fixture that wipes ``spam_rate_log`` and
``spam_events`` at session start. The rate-limit log persists
across pytest runs by design (durable, multi-worker-safe in
production), but that meant a clean-payload test from a prior
run could rate-limit the same submission within the 10-min
window. The fixture gives every run a clean slate while leaving
the seeded ``spam_patterns`` library intact.

**Documentation:**

- New ``docs/Spam-Defense-Pattern.rst`` — full design doc,
  including inheritance pattern for future integrations.
- ``CLAUDE.md``, ``README.rst`` — synced with new endpoint counts
  (36 paths, was 30), table counts (39, was 36), test counts
  (114, was 101), router count (12, was 11), migration count
  (22 numbered files, was 21), docs/ count (18 files, was 17).
- TODO Phase 13 entry tracking everything above.

**SDK regeneration deferred to CI:** the local generate-sdks.sh
hit the same root-owned-files issue as the 2026-04-24 multi-org
release; the CI ``generate-sdks`` job on master merge regenerates
fresh.

.. _client-hub-changelog-2026-04-24b:

2026-04-24 — Live VPS Upgrades + Operational Hardening
==========================================================================

Follow-on to the morning's multi-org work (2026-04-24a). The
multi-org release was deployed to both live VPSes
(Clever Orchid Embroidery and Complete Dental Care Columbia) and
the upgrade exposed three latent issues that all got fixed and
codified for the next release.

**Live deployments:**

- **Clever Orchid** (``client-hub.cleverorchid.com`` /
  ``165.245.130.39``) upgraded via the rebuild path. ``int(11)``
  drift DB-wide (root cause unknown — predates current
  ``install.sh``) made the canonical FK in migration 019
  uncreatable, so the schema was rebuilt from migrations 001-022
  and data restored from a data-only dump. 15 contacts, 17
  communications, 1 affiliation backfilled; zero data loss.
- **Complete Dental Care** (``165.245.141.244``) upgraded via the
  standard path; no drift, ``_schema_migrations`` properly
  populated. 21 contacts, 24 comms, 4 orders preserved.
- **OpsInsights setup completed on Complete Dental Care:** TLS
  cert mounted from Caddy's Let's Encrypt directory, port 3306
  published, iptables ``DOCKER-USER`` allowlist for
  ``52.72.248.4`` and ``52.207.33.249``, ``opsinsights_ro`` user
  with ``REQUIRE SSL``.

**OpsInsights regression on Clever Orchid (root cause + fix):**

The rebuild's ``git reset --hard origin/master`` step reverted
``docker-compose.bundled.yml`` to canonical, wiping the in-place
patches that ``setup-opsinsights-tls.sh`` had applied on
2026-04-18 (port publish, TLS cert mount,
``--ssl-cert``/``--ssl-key`` flags). The recreated MariaDB
container came up without OpsInsights connectivity. The
``opsinsights_ro`` user, GRANTs, iptables rules, and cert
staging directory all survived — only the compose plumbing was
gone. Refactored to a durable override pattern (below) so the
next upgrade doesn't repeat this.

**Refactor — OpsInsights to ``docker-compose.opsinsights.yml`` override:**

- ``scripts/setup-opsinsights-tls.sh`` no longer edits
  ``docker-compose.bundled.yml`` in place. Instead it writes a
  gitignored ``docker-compose.opsinsights.yml`` carrying only the
  OpsInsights additions (port publish, cert mount, ssl flags).
  Docker Compose merges it via
  ``docker compose -f bundled.yml -f opsinsights.yml``.
- Migration logic detects legacy in-place patches and reverts
  them via ``.bak-pre-opsinsights`` or ``git checkout`` before
  writing the override.
- ``scripts/upgrade.sh``, ``scripts/backup.sh``,
  ``scripts/uninstall.sh`` all auto-include the override file
  when present, so every ``docker compose`` invocation matches
  the running container set.
- Both live VPSes migrated to the override pattern. Their
  ``docker-compose.bundled.yml`` is now canonical (matches
  ``origin/master``); OpsInsights state lives only in the
  gitignored override file. Existing ``opsinsights_ro``
  passwords preserved (no ``--rotate-password``).

**New ops scripts:**

- ``scripts/upgrade.sh`` — coordinated VPS upgrade runner that
  codifies the Migration-Strategy.rst Phase 5 deploy sequence.
  Interactive by default; ``--yes`` skips pauses for routine
  reruns. Prints rollback command line at the end with the
  exact backup path and prior HEAD.
- ``scripts/detect-drift.sh`` — exits 0 when ``contacts.id`` is
  the canonical ``BIGINT UNSIGNED``, exit 1 otherwise. Run before
  any upgrade that adds an FK column.
- ``scripts/backfill-schema-tracker.sh`` — one-shot helper to
  populate ``_schema_migrations`` on installs older than mig 018
  (the migration that introduced the tracker). Without this,
  ``bootstrap-migrations.sh`` re-attempts every migration from
  001 onwards and trips on non-idempotent ``ALTER`` in mig 013.

**``bootstrap-migrations.sh`` ``--via-docker`` flag:**

Bundled VPS compose files don't publish MariaDB on 3306 until
OpsInsights setup runs. The host ``mariadb`` client therefore
can't reach ``127.0.0.1:3306`` and the bootstrap script silently
exited after the header. New flag bypasses the published port:
``--via-docker clienthub-mariadb`` runs every mariadb command
via ``docker exec -i``.

**``setup-opsinsights-tls.sh`` smaller fixes:**

- Step 1 now checks the Caddy cert directory before grepping the
  Caddyfile for a literal ``HOSTNAME {`` block. Fixes the false
  positive on installs that use the ``{$DOMAIN}`` template form
  (Complete Dental Care).
- Step 4 ``iptables-persistent`` install now verifies
  ``netfilter-persistent`` actually ended up on PATH. The
  previous ``dpkg -l`` check returned 0 even for packages in
  ``un`` state, so a silent install failure manifested later as
  ``netfilter-persistent: command not found``.
- Step 8 verification switched from ``--ssl=0`` (a soft hint
  that can still negotiate TLS in modern MariaDB clients) to
  ``--skip-ssl`` (the actual disable). Eliminates the false
  positive "REQUIRE SSL not enforced" warning.

**Doc sync:**

CLAUDE.md, README.rst, docs/architecture.rst, TODO.rst headline
numbers refreshed against reality (36 tables + 3 views, 30
endpoint paths, 101 tests across 18 files, 12 shell scripts, 17
docs/ files). New TODO Phase 12 entry tracks all of the above.

.. _client-hub-changelog-2026-04-24a:

2026-04-24 — Multi-Org Refactor + Schema Name Standardization
==========================================================================

Two coordinated changes landed in one release: (1) multi-org
affiliations via a proper junction table (replacing the denormalized
``contacts.organization_id`` cached pointer), and (2) schema-name
standardization on ``clienthub`` across every environment.

**Breaking changes (clean break, no dual versioning):**

- ``/api/v1/contacts`` — ``organization_uuid`` removed from
  create/update requests and responses. Use the new
  ``affiliations`` list instead. Responses now carry
  ``primary_organization_uuid`` (computed from the
  ``is_primary=true`` affiliation) and a nested
  ``affiliations[]`` list.
- ``/api/v1/contacts/{uuid}/summary`` — ``organization`` replaced
  by ``primary_organization_uuid``, ``primary_organization_name``,
  ``primary_role_title``, ``primary_department``.
- Contact phone/email/address create accepts new optional
  ``affiliation_uuid`` to scope work-specific rows.
- ``v_contact_summary`` view rewritten (migration 021) —
  ``organization_id`` column gone; ``organization_name`` now
  sourced from the primary affiliation; new columns
  ``primary_role_title``, ``primary_department``.
- Local Cybertron development DB renamed: ``dev_schema`` →
  ``clienthub`` (backup saved at
  ``backups/dev_schema_pre_rename_20260424_123810.sql``). Sister
  ``~/docker/mariadb/`` project standardized on same name.
  CI test database renamed ``test_schema`` →
  ``clienthub_test`` in ``.github/workflows/ci.yml``.

**Migrations:**

- **019** ``contact_org_affiliations.sql`` — Junction table +
  ``seniority_levels`` lookup (exec/senior/mid/junior/intern/unknown)
  + backfill from ``contacts.organization_id`` + generated-column
  partial-unique index ``ux_coa_one_primary`` enforcing at most
  one primary affiliation per contact at the DB level.
- **020** ``contact_details_affiliation_fk.sql`` — Nullable
  ``affiliation_id`` FK on contact_phones, contact_emails,
  contact_addresses (``ON DELETE SET NULL``).
- **021** ``drop_contacts_organization_id.sql`` — Drops the
  legacy FK + column; rewrites ``v_contact_summary`` to source
  organization info from the primary affiliation.
- **022** ``primary_uniqueness_details.sql`` — Generated-column
  partial-unique indexes on all three detail tables enforcing
  "at most one primary per contact" at the DB level (previously
  service-layer-only).

All four migrations are idempotent (``CREATE TABLE IF NOT EXISTS``,
``ADD COLUMN IF NOT EXISTS``, ``INSERT ... ON DUPLICATE KEY UPDATE``,
INFORMATION_SCHEMA-guarded dynamic SQL for constraints, ``NOT EXISTS``
guarded backfills).

**API surface additions:**

- ``GET /api/v1/contacts/{uuid}/affiliations`` —
  list (with ``active_only`` filter)
- ``POST /api/v1/contacts/{uuid}/affiliations`` — create
- ``PUT /api/v1/contacts/{uuid}/affiliations/{affiliation_uuid}`` —
  update (with primary promotion auto-demoting the current primary)
- ``DELETE /api/v1/contacts/{uuid}/affiliations/{affiliation_uuid}`` —
  hard-delete (auto-promotes another active affiliation to primary
  when the current primary is deleted, if any remain)

**Invariant model:**

- "At most one primary per contact" is now DB-enforced across
  ``contact_org_affiliations``, ``contact_phones``,
  ``contact_emails``, ``contact_addresses`` via virtual generated
  columns (``is_primary_key = IF(is_primary, 1, NULL)``) plus
  composite UNIQUE indexes. NULL doesn't participate in UNIQUE on
  InnoDB/MariaDB, so non-primary rows are unconstrained.
- "At least one primary when any rows exist" is service-layer
  enforced (affiliations only — phone/email/address "at least one"
  is advisory).
- Combined semantics: exactly-one-primary when any rows exist,
  without needing ``BEFORE`` triggers.

**Documentation:**

- New ``docs/Migration-Strategy.rst`` playbook codifying the
  idempotent-migration + TDD-first + bundled-PR pattern for future
  schema refactors.
- ``docs/data-model.rst`` fully updated; also synced the
  previously-stale 014–018 gaps in the Complete Table List
  (entity/junction/lookup/system counts).
- ``docs/api-design.rst`` — new Breaking Changes section at the top
  + Contact Affiliations endpoint group.

**Testing:**

- 12 new tests in ``tests/test_contact_affiliations.py`` covering
  list/create/update/delete, demote-previous-primary, promote-on-delete,
  inline affiliation on ``POST /contacts``, and the contact summary's
  new primary-org fields.
- Total: **101 passing** (was 89).

**SDK regeneration:**

Local regen was blocked by root-owned files in ``sdks/python/docs/``
from a prior container-based generate. CI (``generate-sdks`` job on
master branch) regenerates cleanly on merge. One-time followup:
``sudo chown -R brad:brad sdks/`` on Cybertron to unblock future
local regens.

**Rollout / operations:**

- Cybertron local Cybertron DB cutover executed:
  stop client-hub-api → backup → create ``clienthub`` → restore
  dump → update ``.env`` → restart → smoke test → drop
  ``dev_schema``. Row counts match pre-rename.
- Complete Dental Care VPS already uses ``clienthub`` per the
  bundled deployment pattern — no change needed there.

.. _client-hub-changelog-2026-04-22:

2026-04-22 — README: Prominent One-Line Installer Section
==========================================================================

The one-line ``curl | sudo bash`` installer (``scripts/install.sh``,
shipped in Phase 8) was discoverable only from ``CLAUDE.md`` and the
``docs/Deployment.rst`` guide — there was no mention in ``README.rst``,
which is the first thing anyone provisioning a new VPS looks at. Fixed.

- ``README.rst`` — New **One-Line Installer** chapter placed directly
  after the Overview (above Quick Info) so it is the first actionable
  thing after the project intro. Includes the interactive one-liner,
  the non-interactive form with all flags, and a flag reference table
  (``--mode``, ``--domain``, ``--admin-email``, ``--first-source-code``,
  ``--first-source-name``, ``--sdks``, ``--include-seed-data``,
  ``--install-dir``, ``--non-interactive``). Points to
  ``scripts/smoke-test.sh`` for post-install verification and
  ``docs/Deployment.rst`` for the full guide.
- Fixed stray "Embro idery" typo in the Overview paragraph.
- ``rstcheck --report-level warning README.rst`` — clean.

Installer URL still pointing at
``raw.githubusercontent.com/stancel/client-hub/master/scripts/install.sh``
per Brad — the repo will move eventually but not yet.

.. _client-hub-changelog-2026-04-18b:

2026-04-18 — OpsInsights TLS Fix Verified; Script Defaults to REQUIRE SSL
==========================================================================

Follow-up to the morning's 2026-04-18a entry. Between then and the end
of the day, Brad patched the OpsInsights ADOdb PDO SSL bug, deployed to
production, and verified the fix end-to-end against the Clever Orchid
Client Hub. The MariaDB general log captured 10+ TLS-encrypted
connections from OpsInsights egress IPs across both the production
SaaS path (``52.207.33.249``, AWS NAT Gateway) and the operator path
(``52.72.248.4``, OpenVPN) with zero plaintext attempts. ``REQUIRE SSL``
has been restored on the ``opsinsights_ro`` user. Full defense-in-depth
(IP allowlist + TLS + MariaDB auth + read-only grants) is back in force.

Script + docs updated to reflect the new reality:

- ``scripts/setup-opsinsights-tls.sh`` — ``REQUIRE_SSL`` default flipped
  from ``false`` to ``true``. Flag renamed: ``--require-ssl`` now a no-op
  (kept for back-compat); new ``--no-require-ssl`` for the rare case of
  onboarding against an older OpsInsights build. Verification step
  inverted accordingly — plaintext login must now be REJECTED in the
  default path.
- ``docs/OpsInsights-Direct-TLS-Plan.rst`` — Status line updated from
  "deviations from plan" to "fully verified". Old "Deviation — REQUIRE
  SSL dropped (interim)" section renamed to "History" and rewritten as
  a chronological narrative (interim drop → fix deployed → REQUIRE SSL
  restored → verified by client-side SSL-off test).
- ``docs/OpsInsights-Setup-Prompt.rst`` — Default run invocation no
  longer carries an interim caveat. Flag description inverted. Added
  an IP-role note (``52.207.33.249`` = NAT Gateway, ``52.72.248.4`` =
  OpenVPN) — these were originally labeled reversed in Brad's
  ``connect.opsinsights.com`` public docs, corrected after live
  traffic observation.
- IP role labels corrected throughout all three RST docs.

Clever Orchid Client Hub connection is now production-ready and fully
encrypted in transit. First customer Client Hub deployment closed out.

.. _client-hub-changelog-2026-04-18a:

2026-04-18 — OpsInsights SaaS Connection: Direct MySQL/TLS + IP Allowlist
==========================================================================

First real SaaS-integration pattern proven end-to-end against the
live Clever Orchid Client Hub VPS (``client-hub.cleverorchid.com``
/ ``165.245.130.39``). Two reusable integration plans documented,
one automation script written, first customer onboarded.

- New doc ``docs/OpsInsights-Direct-TLS-Plan.rst`` — the chosen
  connection pattern: MariaDB published on 3306 with a Let's
  Encrypt TLS cert (acquired via Caddy for a second vhost), iptables
  DOCKER-USER chain restricts inbound to the two OpsInsights exit
  IPs (``52.72.248.4`` / ``52.207.33.249``), read-only MariaDB user
  per customer. Full "As Implemented" section documents the actual
  deployed state on Clever Orchid, including the two production
  deviations: global ``require_secure_transport`` not set (would
  break the internal FastAPI connection), and ``REQUIRE SSL`` on
  the user was dropped at runtime because OpsInsights cannot
  negotiate TLS on MySQL connections due to a bug in its hardcoded
  ADOdb PDO driver. See the Deviation section for the full bug
  writeup and the two-line patch for the future OpsInsights
  modernization pass.
- New doc ``docs/OpsInsights-SSH-Tunnel-Plan.rst`` — the alternative
  integration pattern for read/write enrichment work. Preserved as
  a reference plan for when CTI ingest and InvoiceNinja join
  workflows need to write back to Client Hub. Not implemented yet.
- New doc ``docs/OpsInsights-Setup-Prompt.rst`` — the Knowledge
  Transfer prompt for future customer onboarding. Explains what the
  setup script does and why, prerequisites, run invocation,
  verification procedure on both sides, operational notes (cert
  renewal, rotation, revert), and the security model with
  compromise scenarios. Written so a fresh Claude Code session
  opened in ``/opt/client-hub/`` can execute the work end-to-end.
- New script ``scripts/setup-opsinsights-tls.sh`` — parameterized,
  idempotent automation of the whole flow. Adds the Caddyfile vhost,
  waits for ACME, stages the cert, patches
  ``docker-compose.bundled.yml`` for the 3306 publish + TLS mount,
  installs ``iptables-persistent`` and adds ``DOCKER-USER`` allow
  rules, recreates the MariaDB container, creates the read-only
  user, writes and emits credentials. Flags: ``--hostname``,
  ``--allow-ip`` (repeatable), ``--install-dir``, ``--mariadb-user``,
  ``--require-ssl`` (opt-in; default off pending OpsInsights fix),
  ``--rotate-password``, ``--dry-run``, ``--non-interactive``.
- First production customer: Clever Orchid Embroidery. 11 contacts
  / 13 communications as of onboarding. OpsInsights SaaS dashboard
  integration pending verification (the user retries the connection
  on the OpsInsights side before this commit is pushed).

.. _client-hub-changelog-2026-04-11f:

2026-04-11 — Documentation Sync Pass
======================================================================

End-of-day ``bring-repo-in-sync`` audit. No code changes; updated
docs to match current reality after Phases 8, 9, and 10 shipped
in rapid succession.

- ``CLAUDE.md`` — corrected counts (34 tables + 3 views;
  28 endpoint paths; 89 tests / 17 files; 17 prod migrations +
  1 dev); added Admin endpoint category (sources, api-keys,
  events); added note on the ``external_refs_json`` payload
  contract; expanded directory tree with bundled compose files
  and all 8 scripts; added ``v_events_by_source`` to views
  section; added production VPS URL and installer one-liner to
  Key Commands.
- ``README.rst`` — same count corrections in Quick Info,
  architecture diagram, Database Schema section, and Testing
  section; added Admin endpoint rows to API table; added
  ``api_keys``, ``sources``, ``_schema_migrations`` to the entity
  / lookup / system table lists; added ``v_events_by_source``;
  fully rewrote Project Structure tree to list all current
  files, directories, scripts, and docs.
- ``TODO.rst`` — noted current vs. initial counts in Phase 1,
  2, and 5 (schema grew from 31/2 to 34/3; tests from 63 to 89;
  paths from 23 to 28); added Phase 10 section for the
  ``external_refs_json`` fix.
- Claude Code project memory ``project_vision.md`` — updated
  phase list through Phase 10, reflected current counts, added
  notes on live VPS and the payload contract reference.

.. _client-hub-changelog-2026-04-11e:

2026-04-11 — Document external_refs_json Payload Contract
======================================================================

Documentation-only follow-up after the external_refs_json fix was
verified on the live dental care VPS. The server-side round-trip
proved the fix works, but surfaced that the dental care caller is
sending a thin payload and that ``booking.cancelled`` overwrites
``booking.created``.

- ``docs/Cross-Project-Integration.rst`` — added new section
  "external_refs_json Payload Contract" with the canonical JSON
  shape, a "don't shadow — merge" rule for scheduler update
  hooks, and a checklist new Web Factory sites (Clever Orchid,
  etc.) must satisfy before going live.
- ``docs/Dental-Care-Payload-Fix-Prompt.rst`` — new handoff prompt
  for the dental care Next.js session, covering: capturing
  request headers in the booking form server action, enriching
  ``extra`` with scheduler event details, fixing the
  ``booking.cancelled`` overwrite by appending a communication
  row instead of re-upserting the contact, and investigating the
  separate frontdesk cancellation email bug.

No code changes. Client-hub server side is unchanged from
``fa6bf2d``.

.. _client-hub-changelog-2026-04-11d:

2026-04-11 — Fix external_refs_json Data-Loss Bug
======================================================================

Fix for silent data loss on every ``POST /api/v1/contacts``
(and the same issue on Organization and Order create/update):

- **Root cause:** ``external_refs_json`` existed on the ORM models
  for Contact, Organization, and Order but was not declared on any
  Pydantic request schema, so FastAPI silently stripped the field
  from every create/update body before it reached the service
  layer. Every row created via the API had ``external_refs_json``
  NULL even when the client sent rich metadata.
- **Fix (Contact):** added
  ``external_refs_json: dict[str, Any] | None`` to
  ``ContactCreate`` / ``ContactUpdate``; GET/POST/PUT responses now
  return the parsed dict. Service layer serializes dict → JSON
  string on write, deserializes defensively on read (malformed
  rows log a warning and return ``None`` instead of 500).
- **Fix (Organization, Order):** same field added to their inline
  create/update Pydantic schemas; create and GET responses now
  round-trip the value.
- **Tests:** 7 new round-trip tests across
  ``test_contacts.py``, ``test_organizations.py``, and
  ``test_orders.py`` (with value, without value, update,
  deep-nested). ``pytest`` now reports **89 passed** (was 82).
- **Impact:** unblocks the dental care integration's
  ``lib/client-hub.ts`` payload (source_page, ip_address,
  user_agent, nested ``extra`` with appointment_id / service_name
  / staff_name / start_date / total_price) and future Eaglesoft
  sync metadata. Client-side code needs no changes.

.. _client-hub-changelog-2026-04-11c:

2026-04-11 — Post-Deployment Fixes and Hardening
======================================================================

Fixes from first real VPS deployment on
``client-hub-complete-dental-care.onlinesalessystems.com``:

- **Smoke test fix:** removed ``curl -sf`` (which suppresses 4xx
  status codes); now accepts 401 or 403 for unauthenticated access
- **Seed data separation:** moved ``012_seed_test_data.sql`` to
  ``migrations/dev/``; production installs no longer get test data.
  Use ``--with-seed-data`` flag for dev/CI. Updated CI workflow.
- **Cleanup script:** ``scripts/cleanup-test-data.sh`` for removing
  test data from already-contaminated production instances
- **Installer hardening:** DNS pre-flight check for TLS domains,
  ``--include-seed-data`` flag, ``docker-compose.override.yml.example``
  for OpsInsights access
- **Uninstall safety:** preserves ``.env`` and ``.install-summary``
  to ``/root/client-hub-saved/`` before deletion
- **Lookup fix:** phone and email lookup now return ALL contact
  phones and emails (not just the matched one)
- **Admin events endpoint:** ``GET /api/v1/admin/events`` with
  source_code, channel_code, date range filters (root-key-only)
- **82 tests passing** (was 78)

.. _client-hub-changelog-2026-04-11b:

2026-04-11 — Multi-Source Attribution + One-Line Installer
======================================================================

Major implementation based on Installation-Implementation-Prompt.rst:

**Goal A — One-Line Installer:**

- ``scripts/install.sh`` — Ollama-style ``curl|bash`` for Ubuntu/Debian
- ``scripts/uninstall.sh``, ``backup.sh``, ``bootstrap-migrations.sh``,
  ``smoke-test.sh``, ``generate-api-key.sh``
- ``docker-compose.bundled.yml`` (MariaDB + API + Caddy with auto-TLS)
- ``docker-compose.bundled-nodomain.yml`` (MariaDB + API, port 8800)
- ``Caddyfile`` with auto Let's Encrypt

**Goal B — Multi-Source Attribution:**

- Migrations 014-018: ``sources``, ``api_keys`` tables,
  ``first_seen_source_id`` on contacts, ``source_id`` on
  communications, cross-project channel_types (10 new Web Factory
  event codes), ``v_events_by_source`` view, ``_schema_migrations``
  tracking table
- New auth middleware: resolves X-API-Key to SourceContext (root key
  or per-source key)
- Admin router: CRUD for sources + API keys (root-key-only)
- Auto-stamps source_id on contact/communication creation
- Schema now: 34 tables + 3 views

**Goal C — Cross-Project Integration:**

- ``docs/Multi-Source.rst`` — sources vs marketing_sources
- ``docs/Deployment.rst`` — one-liner install guide
- ``docs/Cross-Project-Integration.rst`` — reference lib/client-hub.ts
- ``docs/Data-Privacy.rst`` — PII handling policy
- ``docs/Upgrade.rst`` — upgrade and key rotation guide

**Tests:** 78 passing (63 original + 15 new) across 16 test files

.. _client-hub-changelog-2026-04-11:

2026-04-11 — Full Documentation Refresh
======================================================================

- Rewrote README.rst to reflect complete project state: all 7 phases
  done, 23 endpoints, 63 tests, 3 SDKs, CI/CD pipeline, full
  architecture diagram, endpoint table, project structure tree
- Rewrote CLAUDE.md with current container info, all key commands,
  troubleshooting for the live API, SDK generation, CI/CD details
- Updated architecture.rst with live container layout and integration
  patterns (webhook, lookup, CRUD, direct SQL)
- All docs now accurately reflect the running system

.. _client-hub-changelog-2026-04-05h:

2026-04-05 — All API Endpoints Complete: 63 Tests, 23 Paths
======================================================================

- Implemented remaining routers: organizations, orders, invoices,
  payments, communications, webhooks (InvoiceNinja + Chatwoot),
  business settings
- 63 tests passing across 13 test files in 0.76 seconds
- 23 endpoint paths live on port 8800
- Full order lifecycle: create → add items → change status → invoice
  → record payments (auto-updates balance and status)
- Webhook handlers: InvoiceNinja payment sync, Chatwoot message
  identification and communication logging
- Container rebuilt and verified with curl

.. _client-hub-changelog-2026-04-05g:

2026-04-05 — Phase 5: API Server Live with 30 TDD Tests
======================================================================

- FastAPI server running in Docker on port 8800 (my-main-net)
- 30 tests passing across 6 test files (TDD, real DB)
- Implemented endpoints: health, phone/email lookup, contacts CRUD,
  conversion, marketing opt-outs, preferences, contact summary
- API key auth on all protected routes
- OpenAPI spec available at /openapi.json, Swagger at /docs
- Docker image built and container running as client-hub-api

.. _client-hub-changelog-2026-04-05f:

2026-04-05 — TDD Strategy and SDK Generation Plan
======================================================================

- Added TDD testing strategy to API design: every endpoint must have
  a test written before or alongside it, hitting real DB (not mocks)
- Added SDK generation section: auto-generate Python, PHP, TypeScript
  SDKs from OpenAPI spec via ``scripts/generate-sdks.sh``
- Expanded project structure with full test file listing (one per
  router module)
- Updated TODO.rst with Phase 6 (SDK Generation), Phase 7 (CI/CD
  Pipeline), and expanded Phase 5 with per-endpoint test requirements
- Added Future section to TODO.rst for planned integrations

.. _client-hub-changelog-2026-04-05e:

2026-04-05 — Data-First Reframing and Schema Enhancements
======================================================================

- Reframed project as **data-first customer intelligence microservice**
- Added ``marketing_opt_out_sms/email/phone`` boolean flags to contacts
- Added ``contact_preferences`` table (flexible key-value per contact)
- Created ``v_contact_summary`` view (holistic intelligence: lifetime
  value, order stats, communications, opt-outs, tags, sources)
- Created ``v_contact_last_order`` view (last order details per contact)
- Updated API design with preference, marketing, and intelligence
  endpoints
- Updated all docs (CLAUDE.md, data-model.rst, api-design.rst) to
  reflect data-first approach and new schema objects
- Schema now: 31 tables + 2 views (was 30 tables)

.. _client-hub-changelog-2026-04-05d:

2026-04-05 — Phase 3 Complete: Test Data and Validation
======================================================================

- Inserted realistic test data: 5 contacts (2 clients, 1 prospect,
  1 lead, 1 vendor), 2 organizations, 4 orders with line items,
  3 invoices, 3 payments, 7 communications, 3 notes
- Ran 11 validation queries — all passed with zero issues:
  FK integrity, orphan checks, CTI phone lookup, Chatwoot email
  lookup, prospect→client conversion, order→invoice→payment chain,
  junction tables, channel prefs, data provenance, status audit trail
- Created ``migrations/012_seed_test_data.sql`` for reproducibility

.. _client-hub-changelog-2026-04-05c:

2026-04-05 — Phase 1 Complete: Data Model Design
======================================================================

- Created comprehensive ``docs/data-model.rst`` (30 tables total)
- 17 entity tables: business_settings, contacts, organizations,
  contact_phones, contact_emails, contact_addresses, org_phones,
  org_emails, org_addresses, contact_channel_prefs, contact_notes,
  orders, order_items, order_status_history, invoices, payments,
  communications
- 2 junction tables: contact_tag_map, contact_marketing_sources
- 11 lookup tables: contact_types, phone_types, email_types,
  address_types, channel_types, marketing_sources, order_statuses,
  order_item_types, invoice_statuses, payment_methods, tags
- Full 3NF normalization analysis with documented denormalization
  decisions
- Corrected tenant model: single-tenant (one DB per business), not
  multi-tenant
- Development database: ``clienthub`` on shared MariaDB
  (originally ``dev_schema``; renamed during the
  standardization sweep on 2026-04-24)

.. _client-hub-changelog-2026-04-05b:

2026-04-05 — Align with Shared MariaDB Infrastructure
======================================================================

- Removed standalone MariaDB container from ``docker-compose.yml``
- Switched to shared MariaDB 12.2.2 at ``~/docker/mariadb/`` on port
  3306 via ``my-main-net``
- Updated all docs to reference shared MariaDB and MySQL MCP Server
  (DBHub) for schema design workflow
- ``docker-compose.yml`` now a placeholder for Phase 2 API container
- Updated ``.env.example`` with simplified DB credentials

.. _client-hub-changelog-2026-04-05:

2026-04-05 — Initial Project Scaffolding
======================================================================

- Created project scaffolding with all standard files (CLAUDE.md,
  README.rst, CHANGELOG.rst, TODO.rst, docs/, .gitignore)
- Added ``docker-compose.yml`` (initially with standalone MariaDB)
- Added ``.env.example`` with database credential templates
- Created ``docs/architecture.rst`` with detailed architecture docs
- Created ``init/`` directory for SQL initialization scripts
- Project status: Phase 1 — Data model design
