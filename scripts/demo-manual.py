#!/usr/bin/env python3
"""Writes the demo manual used for the README pictures: an invented studio-and-home setup.

Everything here is made up (machines, people, domains, accounts). Internal hosts use the
reserved home.arpa name, public sites the reserved .example name.

    python3 scripts/demo-manual.py <folder>     # writes <folder>/*.md and <folder>/_inbox/reports.md
"""
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

TODAY = datetime(2026, 12, 12, 9, 0, tzinfo=timezone.utc)
pages = []


def page(title, category, summary, body, *, days=0, hours=0, tags=(), icon=None, pinned=False,
         checks=(), status="active", created_days=None, slug=None, verified=None, verified_by=None, repo=None):
    updated = TODAY - timedelta(days=days, hours=hours)
    created = TODAY - timedelta(days=created_days if created_days is not None else days + 40)
    pages.append(dict(title=title, category=category, summary=summary, body=body.strip("\n"),
                      updated=updated, created=created, tags=list(tags), icon=icon, pinned=pinned,
                      checks=list(checks), status=status, repo=repo,
                      slug=slug or title.lower().replace(" ", "-").replace("(", "").replace(")", "").replace("/", "-").replace(",", "").replace("'", ""),
                      verified=verified if verified is not None else (updated.strftime("%Y-%m-%d")),
                      verified_by=verified_by))


def iso(d):
    return d.strftime("%Y-%m-%dT%H:%M:%S.000Z")


# ---------------------------------------------------------------- Machines
page("Machines at a glance", "Machines", "Five machines, what each one is for, and where it sits.", """
Five machines keep the studio and the house running. [[Atlas]] is where the work happens; [[Harbor]] runs everything that has to stay on.

| Machine | What | Where | Role |
| --- | --- | --- | --- |
| [[Atlas]] | Mac Studio M4 Max | Studio desk | Main work Mac |
| [[Harbor]] | Mac mini M4 | Hall cupboard | Home server, always on |
| [[Pocket]] | MacBook Air M3 | Bag | Travel, talks |
| [[Vault]] | Synology DS923+ | Hall cupboard | Storage, backups |
| [[Sprout]] | Raspberry Pi 5 | Greenhouse | Sensors, watering |

All five are on the home network `home.arpa`; Harbor and Vault are on the UPS.
""", days=3, tags=["machines", "index"], pinned=True, verified_by="walking round the house")

page("Atlas", "Machines", "The main work Mac: Mac Studio on the studio desk. Builds, design, and every agent session.", """
The Mac where the work happens: code, design, video, and every agent session. Everything else either serves it or backs it up.

| What | Value |
| --- | --- |
| Model | Mac Studio (2025), M4 Max, 16-core CPU, 40-core GPU |
| Memory | 64 GB |
| Disk | 2 TB internal, 4 TB Thunderbolt scratch (`Scratch`) |
| macOS | 27.3 |
| Network | `atlas.home.arpa`, 10 GbE to the switch |
| Backups | [[Time Machine to Vault]] hourly, [[Nightly jobs]] for the projects |

> **Keep in mind:** the scratch disk is not backed up. Renders and caches only; nothing that cannot be made again.

## Folders that matter

```
~/Studio/projects     every repo, one folder each
~/Studio/assets       fonts, brand files, stock (synced from Vault)
~/Studio/inbox        downloads land here; Download sorter files them
```

## Facts

- 2026-12-08: macOS 27.3 installed; Xcode 27.2 next to it.
- 2026-11-20: scratch disk replaced after SMART warnings (old one in the drawer, wiped).
- 2026-10-02: memory pressure fine with three agents and a 4K timeline open.

## Related

[[Harbor]] · [[Vault]] · [[Claude Code]] · [[Restore Atlas from Time Machine]]
""", days=0, hours=1, tags=["machines", "mac"], checks=["app Safari 26.2", "cli git"], verified_by="System Information and a look at the desk")

page("Harbor", "Machines", "Mac mini in the hall cupboard: the home server. Photos, media, documents and the dashboard.", """
The always-on Mac. It runs the home services and wakes for nothing else.

| What | Value |
| --- | --- |
| Model | Mac mini (2024), M4, 24 GB |
| Disk | 512 GB internal; services' data on [[Vault]] over SMB |
| macOS | 27.3, auto-login off, restarts after a power cut |
| Network | `harbor.home.arpa`, fixed address 10.0.1.20 |
| Remote | Screen Sharing and SSH from [[Atlas]] and [[Pocket]] only |

## Runs

[[Photo library]] · [[Jellyfin]] · [[Paperless-ngx]] · [[Home dashboard]] · [[Caddy reverse proxy]] · [[Postgres]]

> **Verified** 2026-12-05 by listing its containers and launch agents.
""", days=7, tags=["machines", "server"], verified_by="listing its containers and launch agents")

page("Pocket", "Machines", "MacBook Air for travel and talks. Same dotfiles as Atlas, fewer apps.", """
The travel Mac. It carries the [[dotfiles]] and a slim set of apps, and reaches home through [[Tailscale]].

- MacBook Air 13", M3, 16 GB, 512 GB.
- FileVault on; the recovery key is in the password manager under "Pocket FileVault".
- Before a trip: run `brew upgrade`, check [[Tailscale]] connects, charge the USB-C adapter.
""", days=26, tags=["machines", "mac"])

page("Vault", "Machines", "Synology NAS: the photo archive, Time Machine target, and nightly project backups.", """
Storage for everything that must not get lost.

| Volume | Size | Holds |
| --- | --- | --- |
| `photos` | 8 TB | The [[Photo library]] originals |
| `timemachine` | 4 TB | [[Time Machine to Vault]] for Atlas and Pocket |
| `backup` | 4 TB | [[Nightly jobs]] project copies |
| `media` | 6 TB | [[Jellyfin]] library |

Disks: 4 × 8 TB in SHR-1. A monthly scrub runs on the first Sunday (DSM schedule).
""", days=12, tags=["machines", "storage"])

page("Sprout", "Machines", "Raspberry Pi 5 in the greenhouse: soil sensors and the watering valve.", """
Reads three soil sensors every ten minutes and opens the valve when the beds run dry. Reports to [[Home Assistant]].

- Raspberry Pi OS 13, on a 64 GB card plus a USB SSD for logs.
- `sprout.home.arpa`; SSH key only.
- When it goes quiet: see [[Sprout stops reporting]].
""", days=33, tags=["machines", "pi"])

# ---------------------------------------------------------------- Services
page("Services index", "Services", "Every service on Harbor: address, how to restart, and its page.", """
Everything on [[Harbor]] runs in Docker, behind [[Caddy reverse proxy]].

| Service | Address | Page |
| --- | --- | --- |
| Photos | `photos.home.arpa` | [[Photo library]] |
| Media | `media.home.arpa` | [[Jellyfin]] |
| Documents | `docs.home.arpa` | [[Paperless-ngx]] |
| Dashboard | `home.home.arpa` | [[Home dashboard]] |
| Database | port 5432 | [[Postgres]] |
""", days=5, tags=["services", "index"], pinned=True)

page("Photo library", "Services", "Immich on Harbor: every photo from the phones, originals on Vault.", """
Every photo and video from the two phones lands here within a minute of being taken.

## Where

- Runs on [[Harbor]], in Docker (`~/services/immich/docker-compose.yml`).
- Address: `https://photos.home.arpa` through [[Caddy reverse proxy]].
- Originals: `smb://vault.home.arpa/photos`; thumbnails and the database stay on Harbor.

## How to start and stop

```
cd ~/services/immich
docker compose up -d        # start
docker compose down         # stop
docker compose pull && docker compose up -d   # update
```

## Ports

| Port | What |
| --- | --- |
| 2283 | Web and app API (Caddy forwards to it) |
| 5432 | Its own [[Postgres]] |

## Logs

`docker compose logs -f immich-server`, or the dashboard's Photos tile.

## How to recover

1. Check [[Vault]] is mounted on Harbor: `ls /Volumes/photos`.
2. Restart the stack (above).
3. Still down: restore the database from last night's dump, see [[Restore a service database]].

> **Verified** 2026-12-11 by uploading a test photo from a phone.
""", days=1, tags=["services", "photos"], checks=["port 2283 node"], verified_by="uploading a test photo from a phone")

page("Jellyfin", "Services", "Films and shows for the TV, from Vault's media volume.", """
Media server for the living-room TV and the phones.

- On [[Harbor]] in Docker; library on [[Vault]] `media`.
- `https://media.home.arpa`. Users: the household, no guests.
- New films go into `media/films/<Title (Year)>/`; it scans every hour.
""", days=18, tags=["services", "media"])

page("Paperless-ngx", "Services", "Scanned letters, bills and receipts, searchable. The scanner sends straight to it.", """
The document scanner in the study sends PDFs to the consume folder; Paperless reads them, tags them and files them.

- `https://docs.home.arpa`, on [[Harbor]].
- Consume folder: `smb://harbor.home.arpa/consume`.
- Tags that matter for the tax year: `tax-2026`, `receipts`, `insurance`.
""", days=9, tags=["services", "documents"])

page("Home dashboard", "Services", "One page with every service's state, the weather and the greenhouse.", """
A Homepage dashboard: one tile per service, plus [[Sprout]]'s soil readings and the [[Weather API]].

- `https://home.home.arpa`, on [[Harbor]].
- Config: `~/services/homepage/config/services.yaml`.
""", days=21, tags=["services", "dashboard"])

page("Caddy reverse proxy", "Services", "Gives every service its home.arpa name and a local certificate.", """
Caddy answers for `*.home.arpa` on [[Harbor]] and forwards each name to its container.

```
photos.home.arpa { reverse_proxy localhost:2283 }
media.home.arpa  { reverse_proxy localhost:8096 }
docs.home.arpa   { reverse_proxy localhost:8000 }
```

Its local certificate authority is trusted on [[Atlas]], [[Pocket]] and the phones.
""", days=15, tags=["services", "network"])

page("Postgres", "Services", "One Postgres 17 for the services that need a database.", """
Shared by [[Photo library]] and [[Paperless-ngx]]. Dumped every night by [[Nightly jobs]].

- Port 5432, only on Harbor's own address.
- Dumps: `smb://vault.home.arpa/backup/postgres/<date>.sql.gz`, 30 kept.
""", days=15, tags=["services", "database"], checks=["port 5432 postgres"])

page("Tailscale", "Services", "Reaches home from anywhere: Atlas, Pocket, Harbor and the phones.", """
A private network over the internet, so [[Pocket]] and the phones reach Harbor's services away from home.

- Machines: [[Atlas]], [[Harbor]], [[Pocket]], two phones.
- Harbor advertises `10.0.1.0/24` so `*.home.arpa` works on the road.
""", days=40, tags=["services", "network"])

# ---------------------------------------------------------------- Self-hosted
page("Home Assistant", "Self-hosted", "Lights, heating, the greenhouse valve, and the alerts that matter.", """
Runs as a VM on [[Harbor]]. Talks to [[Sprout]], the thermostat and the hall lights.

- `http://ha.home.arpa:8123`
- Alerts go to the phones: greenhouse too dry, front door open after 23:00, Vault offline.
""", days=11, tags=["self-hosted", "home"])

page("Vaultwarden", "Self-hosted", "The household's passwords, synced to every device.", """
A Bitwarden-compatible server on [[Harbor]]. Backed up nightly with [[Nightly jobs]].

> **Keep in mind:** the admin page is off. Turn it on only for an upgrade, then off again.
""", days=44, tags=["self-hosted", "passwords"])

page("Syncthing", "Self-hosted", "Keeps the assets folder the same on Atlas, Pocket and Vault.", """
Syncs `~/Studio/assets` between [[Atlas]], [[Pocket]] and [[Vault]]. Vault keeps 30 days of old versions.
""", days=52, tags=["self-hosted", "sync"])

page("Uptime Kuma", "Self-hosted", "Pings every service each minute and tells the phones when one stops.", """
On [[Harbor]] at `http://status.home.arpa`. It watches the [[Services index]] list plus [[Tidewater site]].
""", days=30, tags=["self-hosted", "monitoring"])

# ---------------------------------------------------------------- Automations
page("Nightly jobs", "Automations", "What runs every night on Atlas and Harbor, in what order, and where it reports.", """
Small jobs that keep things backed up and tidy while everyone sleeps. Each one writes a line to `~/Library/Logs/nightly.log` and stays quiet unless it fails.

| Time | Machine | Job | Takes |
| --- | --- | --- | --- |
| 01:00 | Harbor | [[Postgres]] dump to Vault | 2 min |
| 01:15 | Harbor | [[Vaultwarden]] backup | 1 min |
| 02:00 | Atlas | Projects to `vault/backup` (rsync) | 6 min |
| 02:30 | Atlas | `brew update` and outdated list | 1 min |
| 03:00 | Vault | Snapshot of `photos` and `backup` | 1 min |
| 06:30 | Atlas | [[Calendar digest]] for the morning | 10 s |

## Where they live

- Atlas: `~/Library/LaunchAgents/studio.nightly.*.plist`
- Harbor: `~/services/cron/crontab`

## When one fails

The job sends a notification to the phones with its log line. Run it again by hand:

```
launchctl kickstart -k gui/$(id -u)/studio.nightly.projects
```

> **Verified** 2026-12-10 by reading last night's log on both machines.
""", days=2, tags=["automations", "backup"], checks=["launchd studio.nightly.projects running"], verified_by="reading last night's log on both machines")

page("Time Machine to Vault", "Automations", "Hourly Time Machine backups of Atlas and Pocket to the NAS.", """
Both Macs back up every hour to [[Vault]]'s `timemachine` volume, each as its own user with a 2 TB quota.

| Mac | Quota | Oldest backup kept |
| --- | --- | --- |
| [[Atlas]] | 2 TB | about 9 months |
| [[Pocket]] | 1 TB | about 14 months |

Excluded on Atlas: the scratch disk, `~/Library/Caches`, `~/Studio/projects/*/build`.
""", days=10, tags=["automations", "backup"])

page("Weekly disk report", "Automations", "Every Monday: how full each disk is, mailed as one short table.", """
Runs Monday 07:00 on [[Harbor]]. Reads [[Vault]]'s volumes and Atlas's scratch disk; mails the table when anything is over 80 %.
""", days=6, tags=["automations", "storage"])

page("Photo import", "Automations", "Camera cards dropped into the inbox go to the Photo library by themselves.", """
A folder action on [[Atlas]]: anything copied into `~/Studio/inbox/camera` is uploaded to the [[Photo library]] and moved to `done/`.
""", days=19, tags=["automations", "photos"])

page("Download sorter", "Automations", "Files the Downloads folder every hour by kind.", """
Hazel rules on [[Atlas]]: installers to `~/Studio/inbox/installers`, PDFs to [[Paperless-ngx]]'s consume folder, images to `inbox/images`. Anything older than 30 days goes to the Trash.
""", days=37, tags=["automations", "files"])

page("Backup check", "Automations", "Once a week, restores one random file from each backup to prove it works.", """
Sunday 10:00 on [[Atlas]]: picks one file from Time Machine, one from `vault/backup`, one Postgres dump; restores each to a temp folder and compares. Results in [[Weekly maintenance day]].
""", days=8, tags=["automations", "backup"])

page("Calendar digest", "Automations", "A short morning note: today's meetings, deliveries, and the weather.", """
06:30 on [[Atlas]]. Reads the calendars and the [[Weather API]]; writes one note to the phone.
""", days=13, tags=["automations", "calendar"])

# ---------------------------------------------------------------- Agents
page("Agents on this Mac", "Agents", "Every agent, where its settings live, and which one writes this manual.", """
Six agents work on [[Atlas]]. [[Claude Code]] is the operator; the others read the manual and report.

| Agent | Settings |
| --- | --- |
| [[Claude Code]] | `~/.claude.json` |
| [[Cursor]] | `~/.cursor/mcp.json` |
| [[Goose]] | `~/.config/goose/config.yaml` |
| [[Grok]] | `~/.grok/config.toml` |
| [[Hermes]] | `~/.hermes/config.yaml` |
| [[OpenCode]] | `~/.config/opencode/opencode.json` |
""", days=4, tags=["agents", "index"], pinned=True)

page("Claude Code", "Agents", "The agent that edits this manual. Config in ~/.claude.json, skills in ~/.claude/skills.", """
Anthropic's coding agent in the terminal. It is the manual's operator: the one agent that writes pages.

## Where it lives

| What | Path |
| --- | --- |
| MCP servers | `~/.claude.json` (user scope) |
| Skills | `~/.claude/skills/` |
| Hooks | `~/.claude/hooks/`, see [[Block rm -rf]] |
| Rules | `~/.claude/CLAUDE.md` |

## Wired MCP servers

[[Personal Ops Manual MCP]], [[Context7]], [[GitHub MCP]], [[Playwright]], [[Notes MCP]].

## Start a session

```
cd ~/Studio/projects/tidewater && claude
```

> **Verified** 2026-12-12 by reading ~/.claude.json.
""", days=0, hours=3, tags=["agent", "operator"], icon="claude-code", checks=["cli python3"], verified_by="reading ~/.claude.json")

page("Cursor", "Agents", "Editor with an agent. MCP servers in ~/.cursor/mcp.json.", """
Used for longer refactors in [[Tidewater]]. Reads the manual through [[Personal Ops Manual MCP]].
""", days=8, tags=["agent", "editor"], icon="cursor")

page("Goose", "Agents", "Block's open agent. Config ~/.config/goose/config.yaml, extensions listed there.", """
Runs the [[Weekly maintenance day]] checklist on Fridays. Extensions: the manual's MCP server and [[Filesystem MCP]].
""", days=10, tags=["agent"], icon="goose")

page("Grok", "Agents", "xAI's coding CLI. Config ~/.grok/config.toml with one table per MCP server.", """
Second opinion on code reviews. Reads the manual; files reports with `report_change`.
""", days=11, tags=["agent"], icon="grok")

page("Hermes", "Agents", "The always-on helper on Harbor. Restart after config changes.", """
Answers on the phones and watches [[Uptime Kuma]] alerts. Runs on [[Harbor]] as a launch agent.
""", days=16, tags=["agent", "server"], icon="hermes")

page("OpenCode", "Agents", "Open-source terminal agent. Config ~/.config/opencode/opencode.json.", """
Tried for local models over [[OpenRouter]]. Kept for quick questions.
""", days=24, tags=["agent"], icon="opencode")

# ---------------------------------------------------------------- MCP
page("Personal Ops Manual MCP", "MCP (mine)", "This manual as seven read-only tools for every agent.", """
The manual as seven tools for every agent on [[Atlas]]. Pages are read only; readers tell the operator what changed through the inbox.

| Tool | What it does |
| --- | --- |
| `list_categories` | The categories and how many pages each holds |
| `search_documents` | Words in titles, summaries and bodies |
| `get_document` | One page in full |
| `get_stale` | Pages not verified for a while |
| `report_change` | Adds a line to `_inbox/reports.md` |

## Related

[[Claude Code]] · [[Goose]] · [[Notes MCP]]
""", days=6, tags=["mcp"], checks=["mcp personal-ops-manual"])

page("Notes MCP", "MCP (mine)", "The studio's notes folder as search and read tools.", """
A small server over `~/Studio/notes`. Read-only. Source in [[notes-mcp]].
""", days=20, tags=["mcp"])

page("Home MCP", "MCP (mine)", "Home Assistant's lights, heating and greenhouse, for agents. Read and suggest only.", """
Lets [[Hermes]] read [[Home Assistant]] states. It can suggest an action; a person presses the button.
""", days=29, tags=["mcp", "home"])

page("Context7", "MCP (third-party)", "Current library docs for agents.", """
Up-to-date docs for libraries, so agents do not code from memory. Wired in [[Claude Code]] and [[Cursor]].
""", days=14, tags=["mcp", "docs"])

page("GitHub MCP", "MCP (third-party)", "Repos, issues and pull requests over MCP.", """
GitHub's own server. Token scope: the studio's repos only. See [[GitHub account]].
""", days=22, tags=["mcp", "github"])

page("Playwright", "MCP (third-party)", "A browser agents can drive for tests.", """
Used to check [[Tidewater site]] after each deploy.
""", days=35, tags=["mcp", "browser"])

page("Filesystem MCP", "MCP (third-party)", "Read access to the projects folder for agents without their own.", """
Limited to `~/Studio/projects`. Used by [[Goose]].
""", days=41, tags=["mcp", "files"])

# ---------------------------------------------------------------- Skills
page("Release checklist skill", "Skills", "The steps every app release follows, as a skill agents load.", """
Bump, notes, build, notarize, tag, upload, check the download. Used for [[Tidewater]].
""", days=17, tags=["skills", "release"])

page("Morning brief skill", "Skills", "Reads the calendar digest and the overnight alerts into one short note.", """
Pairs with [[Calendar digest]] and [[Uptime Kuma]].
""", days=31, tags=["skills"])

# ---------------------------------------------------------------- Domains
page("tidewater.example", "Domains", "The app's website and download page. DNS at Cloudflare, site on Vercel.", """
| Record | Points to |
| --- | --- |
| `tidewater.example` | Vercel (A and AAAA) |
| `www` | CNAME to the apex |
| `dl` | R2 bucket for downloads |

Renews 2027-04-18, auto-renew on, at [[Cloudflare account]].
""", days=27, tags=["domains"], icon="cloudflare")

page("home.arpa", "Domains", "The home network's own names. Never on the public internet.", """
Answered by the router and [[Caddy reverse proxy]]. `home.arpa` is reserved for home networks, so it cannot clash with a real site.
""", days=60, tags=["domains", "network"])

page("studio-notes.example", "Domains", "Parked. Held for a blog that may come later.", """
No records except the parking page. Renews 2027-02-02.
""", days=70, tags=["domains"], status="parked")

# ---------------------------------------------------------------- Deployments
page("Tidewater site", "Deployments", "The app's website on Vercel, built from the site folder on every push.", """
- Repo: [[Tidewater]], folder `site/`.
- Vercel project `tidewater-site`; production branch `main`.
- After a deploy, [[Playwright]] opens the download page and checks the button.
""", days=4, tags=["deployments", "web"], icon="vercel")

page("Docs site", "Deployments", "The help pages for Tidewater, static, on Cloudflare Pages.", """
Built from `docs/` in [[Tidewater]]. Preview on every pull request.
""", days=23, tags=["deployments", "web"])

# ---------------------------------------------------------------- Recovery
page("Recovery index", "Recovery", "What to do when something breaks, in the order to try.", """
Step-by-step pages for the days something breaks: a dead Mac, lost data, a full disk, a quiet greenhouse, a lost phone.

| When | Page |
| --- | --- |
| Atlas will not start or the disk is gone | [[Restore Atlas from Time Machine]] |
| A service lost its data | [[Restore a service database]] |
| Vault is almost full | [[Vault almost full]] |
| The greenhouse went quiet | [[Sprout stops reporting]] |
| A phone with the 2FA codes is lost | [[Lost 2FA device]] |
""", days=9, tags=["recovery", "index"], pinned=True)

page("Restore Atlas from Time Machine", "Recovery", "Atlas will not start or its disk is gone: back to yesterday in about three hours.", """
Use this when [[Atlas]] will not start, or after a new internal disk. It brings back everything from the last hourly backup on [[Vault]].

## Before you start

- A second Mac ([[Pocket]]) to read this page and the passwords.
- Atlas on Ethernet; Wi-Fi is too slow for 1.6 TB.
- About three hours.

## Steps

1. Start Atlas in recovery: hold the power button until "Loading startup options", then Options.
2. Pick **Restore from Time Machine**.
3. Choose the network disk `vault.home.arpa/timemachine`; sign in as `tm-atlas` (password manager, "Vault Time Machine").
4. Pick the newest backup of `Atlas`, then the internal disk as the target.
5. Wait. It shows about 3 hours for 1.6 TB on 10 GbE.
6. After the restart, sign in and let Spotlight and Photos finish indexing before judging speed.
7. Reconnect the scratch disk; it is not in the backup (see [[Atlas]]).

## To confirm

- [ ] `~/Studio/projects` opens and `git status` is clean in two repos.
- [ ] [[Claude Code]] starts and lists its MCP servers.
- [ ] [[Nightly jobs]] are loaded: `launchctl list | grep studio.nightly`.
- [x] Time Machine shows Vault as the backup disk again.

> **Last run:** 2026-11-20, after the scratch disk swap. Took 2 h 40 min.

> **Verified** 2026-11-20 by doing it.
""", days=22, tags=["recovery", "mac"], verified_by="doing it")

page("Restore a service database", "Recovery", "Bring a service's Postgres back from last night's dump.", """
1. Stop the service (`docker compose down`).
2. Copy the newest dump from `vault/backup/postgres/`.
3. `gunzip -c <date>.sql.gz | docker exec -i postgres psql -U postgres`
4. Start the service and check one record by hand.
""", days=15, tags=["recovery", "database"])

page("Vault almost full", "Recovery", "Over 90 %: what to move, what to delete, and what never to touch.", """
- First: empty `#recycle` on each volume.
- Then: old Time Machine backups are thinned by themselves; do not delete them by hand.
- Never: `photos` originals.
""", days=34, tags=["recovery", "storage"])

page("Sprout stops reporting", "Recovery", "The greenhouse Pi went quiet: power, network, then the card.", """
1. Is the green light on? No: the plug in the greenhouse, then the fuse.
2. `ping sprout.home.arpa` from [[Atlas]].
3. Still nothing: swap the SD card for the spare in the drawer (it holds last month's image).
""", days=33, tags=["recovery", "pi"])

page("Lost 2FA device", "Recovery", "A phone with the authenticator is lost: which codes are where.", """
Backup codes are in the password manager, one note per account. The second phone holds the same authenticator. Start with the [[Apple Account]], then [[GitHub account]].
""", days=58, tags=["recovery", "accounts"])

# ---------------------------------------------------------------- APIs
page("OpenRouter", "APIs", "One key for many models, used by OpenCode and two scripts.", """
Key in the password manager ("OpenRouter studio"); monthly cap 40 USD. Account: [[OpenRouter account]].
""", days=12, tags=["apis", "ai"], icon="openrouter")

page("Weather API", "APIs", "Forecasts for the dashboard and the morning digest.", """
Free tier, 1,000 calls a day; we use about 150. Used by [[Home dashboard]] and [[Calendar digest]].
""", days=46, tags=["apis"])

page("Maps API", "APIs", "Static maps on Tidewater's share cards.", """
Restricted to the app's bundle id and `tidewater.example`.
""", days=63, tags=["apis"])

# ---------------------------------------------------------------- Maintenance
page("How this manual works", "Maintenance", "Where the files live, how agents reach them, and who may change them.", """
One folder of Markdown pages describes this setup. The folder is the truth; the app and the MCP server are two windows onto it.

| What | Where |
| --- | --- |
| Pages | `~/Documents/Ops-manual/` |
| Inbox | `_inbox/reports.md` |
| App | `/Applications/Personal Ops Manual.app` |
| MCP server | inside the app, `Contents/Resources/ops-manual-mcp.mjs` |

Only the operator ([[Claude Code]]) writes pages. Every other agent reads and files a line with `report_change`.
""", days=5, tags=["manual", "index"])

page("Weekly maintenance day", "Maintenance", "Friday's list: updates, backups proven, stale pages, the inbox.", """
- [ ] `brew upgrade` on [[Atlas]] and [[Harbor]]
- [ ] [[Backup check]] results read
- [ ] Stale pages in this manual verified or fixed
- [ ] Inbox empty
""", days=1, tags=["maintenance"])

page("Monthly updates", "Maintenance", "First Saturday: macOS, DSM, the Pi, and the containers.", """
Order: [[Vault]] (DSM), [[Harbor]] (macOS, then containers), [[Sprout]] (apt), [[Atlas]] last.
""", days=38, tags=["maintenance"])

# ---------------------------------------------------------------- GitHub
page("Tidewater", "GitHub", "The tide-and-weather app for iPhone and Mac. Public, MIT.", """
A small app that shows the tides and the wind for a stretch of coast. iPhone and Mac.

| What | Value |
| --- | --- |
| Latest release | 1.4.2 (2026-12-03) |
| Install | App Store, or `brew install --cask tidewater` |
| Repo state | `main` clean; 2 open issues, 1 open pull request |
| Needs | macOS 26 or iOS 26 |

## Release

```
./release.sh 1.4.3      # bump, build, notarize, tag, upload
```

Follows the [[Release checklist skill]]. The site is [[Tidewater site]], help pages [[Docs site]].

> **Verified** 2026-12-03 by installing the release on Pocket.
""", days=9, tags=["github", "app"], checks=["app Tidewater 1.4.2 notarized"], verified_by="installing the release on Pocket", repo="demo-studio-example/tidewater")

page("dotfiles", "GitHub", "Shell, Git and editor settings for Atlas and Pocket. Private.", """
`git clone` then `./install.sh`; it links into `~`. Machine-only bits live in `~/.zshrc.local`.
""", days=19, tags=["github"], repo="demo-studio-example/dotfiles")

page("home-automations", "GitHub", "Scripts behind the nightly jobs and the photo import. Private.", """
Source of [[Nightly jobs]], [[Photo import]] and [[Weekly disk report]].
""", days=2, tags=["github", "automations"], repo="demo-studio-example/home-automations")

page("notes-mcp", "GitHub", "The Notes MCP server. Public, MIT.", """
Source of [[Notes MCP]]. Node 22, one file.
""", days=20, tags=["github", "mcp"], repo="demo-studio-example/notes-mcp", slug="repo-notes-mcp")

# ---------------------------------------------------------------- Accounts
page("Apple Account", "Accounts", "The studio's Apple account: App Store Connect, iCloud, the developer program.", """
Developer program renews 2027-03-14. Two people have App Store Connect access. 2FA on both phones.
""", days=28, tags=["accounts"], icon="apple")

page("GitHub account", "Accounts", "The studio organisation and the personal account that owns it.", """
Organisation `tidewater-studio`. Tokens: one for [[GitHub MCP]], one for releases; both expire in 90 days.
""", days=14, tags=["accounts"], icon="github")

page("Cloudflare account", "Accounts", "DNS for the public domains and the R2 download bucket.", """
Holds [[tidewater.example]] and [[studio-notes.example]].
""", days=27, tags=["accounts"], icon="cloudflare")

page("Vercel account", "Accounts", "Hosts the Tidewater website. Hobby plan.", """
One project: [[Tidewater site]].
""", days=30, tags=["accounts"], icon="vercel")

page("OpenRouter account", "Accounts", "Pay-as-you-go model access. Monthly cap set.", """
See [[OpenRouter]] for the key and the cap.
""", days=12, tags=["accounts"], icon="openrouter")

page("UptimeRobot account", "Accounts", "Outside check on the public site, every five minutes.", """
Watches [[Tidewater site]] from outside the house; [[Uptime Kuma]] watches the inside.
""", days=45, tags=["accounts"], icon="uptimerobot")

page("ElevenLabs account", "Accounts", "Voices for Tidewater's spoken tide alerts.", """
Starter plan. Key in the password manager ("ElevenLabs Tidewater").
""", days=54, tags=["accounts"], icon="elevenlabs")

# ---------------------------------------------------------------- Hooks
page("Block rm -rf", "Hooks", "Stops agents from deleting folders outright; they use the Trash.", """
A pre-tool hook for [[Claude Code]]: a recursive `rm` is refused with a hint to move the folder to the Trash instead.
""", days=25, tags=["hooks", "safety"])

page("Notify on finish", "Hooks", "A quiet notification when a long agent task ends.", """
Stop hook: one notification with the session's name, only when the task ran over five minutes.
""", days=39, tags=["hooks"])

# ---------------------------------------------------------------- CLI tools
page("CLI tools on this Mac", "CLI tools", "The command-line tools Atlas relies on, and how each was installed.", """
The tools scripts and agents call on [[Atlas]]. Homebrew installs keep their versions in the Drift checks.

| Tool | From | Page |
| --- | --- | --- |
| `gh` | Homebrew | [[gh]] |
| `rg` | Homebrew | [[ripgrep]] |
| `jq` | macOS | [[jq]] |
| `uv` | Homebrew | [[uv]] |
| `ffmpeg` | Homebrew | [[ffmpeg]] |
""", days=7, tags=["cli", "index"], pinned=True)

page("gh", "CLI tools", "GitHub's command line: releases, pull requests, the API.", """
Signed in as the studio's release account. `gh release create` is used by [[Tidewater]]'s release script.
""", days=7, tags=["cli"], checks=["cli gh 2.80.0"])

page("ripgrep", "CLI tools", "Fast search through code and notes.", """
`rg -n "pattern" ~/Studio/projects`. Agents use it too.
""", days=48, tags=["cli"], checks=["cli rg"])

page("jq", "CLI tools", "JSON in the terminal. Comes with macOS.", """
Used by the [[Nightly jobs]] scripts to read Docker's state.
""", days=55, tags=["cli"], checks=["cli jq"])

page("uv", "CLI tools", "Python versions and tools, fast.", """
`uv tool install` for small Python tools; no system Python touched.
""", days=31, tags=["cli"])

page("ffmpeg", "CLI tools", "Cuts and converts the app's promo videos.", """
`ffmpeg -i in.mov -vf scale=1920:-2 -c:v libx264 -crf 20 out.mp4`
""", days=42, tags=["cli", "video"], checks=["cli ffmpeg 7.0"])

# ---------------------------------------------------------------- App Store
page("Tidewater for iPhone", "App Store", "Version 1.4.2 live; 1.4.3 waiting for review.", """
| What | Value |
| --- | --- |
| Live | 1.4.2 |
| In review | 1.4.3, sent 2026-12-11 |
| Rating | 4.8 (212) |

Source: [[Tidewater]].
""", days=1, tags=["app-store"])

page("Pocket Timer", "App Store", "A tiny focus timer. Live, no updates planned.", """
Version 2.0.1. Kept on sale; issues answered once a month.
""", days=66, tags=["app-store"], status="parked")


# ---------------------------------------------------------------- inbox
INBOX = """# Reports for the operator

Agents file a line here with `report_change`; the operator applies it and ticks it.

## From readers
- [ ] 2026-12-11 16:40 UTC · grok · page: Jellyfin · library moved to media/films-4k for the new TV; page still says media/films · evidence: ls on vault.home.arpa/media
- [ ] 2026-12-12 07:05 UTC · goose · page: Weekly maintenance day · Backup check now also restores one Vaultwarden file; add it to the list · evidence: Backup check log 2026-12-06
- [ ] 2026-12-12 08:20 UTC · hermes · page: Harbor · Harbor restarted at 03:12 after a power cut and came back fine; add the date to its facts
- [x] 2026-12-09 10:15 UTC · cursor · page: Tidewater · release 1.4.2 is out; page said 1.4.1
"""


def frontmatter(p):
    lines = ["---", f"title: {p['title']}", f"category: {p['category']}", f"summary: {p['summary']}", "tags:"]
    lines += [f"  - {t}" for t in p["tags"]] or ["  []"]
    lines += [f"createdAt: {iso(p['created'])}", f"updatedAt: {iso(p['updated'])}", f"id: demo-{p['slug']}",
              f"status: {p['status']}"]
    if p["icon"]:
        lines.append(f"icon: {p['icon']}")
    if p["pinned"]:
        lines.append("pinned: true")
    if p["repo"]:
        lines.append(f"repo: {p['repo']}")
    if p["checks"]:
        lines.append("checks:")
        lines += [f"  - {c}" for c in p["checks"]]
    lines.append("---")
    return "\n".join(lines)


def main():
    out = Path(sys.argv[1]).expanduser()
    (out / "_inbox").mkdir(parents=True, exist_ok=True)
    for p in pages:
        body = p["body"]
        if "> **Verified**" not in body:
            by = p["verified_by"] or "reading it against the machine"
            body += f"\n\n> **Verified** {p['verified']} by {by}."
        (out / f"{p['slug']}.md").write_text(f"{frontmatter(p)}\n\n{body}\n", encoding="utf-8")
    (out / "_inbox" / "reports.md").write_text(INBOX, encoding="utf-8")
    cats = {}
    for p in pages:
        cats[p["category"]] = cats.get(p["category"], 0) + 1
    print(f"{len(pages)} pages in {len(cats)} categories -> {out}")


if __name__ == "__main__":
    main()
