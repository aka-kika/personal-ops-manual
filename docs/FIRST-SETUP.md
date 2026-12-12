# First setup

How to stand up the Personal Ops Manual on a machine and fill it, whether you
do it yourself or hand the job to an agent. Read `PHILOSOPHY.md` first: one
operator writes, everyone else reads and reports.

## 1. Install the app

Download the zip from Releases and drop the app into `/Applications`, or
build it:

```bash
git clone https://github.com/aka-kika/personal-ops-manual.git
cd personal-ops-manual
brew install xcodegen   # once
./build.sh --install    # Release build, ad hoc signed, into /Applications
```

macOS 26 or newer; Xcode 27 to build. Open the app once. In Settings, General,
point it at the folder that will hold the pages (default
`~/Documents/Personal Ops Manual`). An empty folder is fine; the app creates
it. If you keep notes in Obsidian or similar, a folder inside that vault works
well: the pages are plain Markdown.

## 2. Connect the MCP server to every reader

The server ships inside the app; it needs Node 18 or newer (`node --version`).
In Settings, Agents, press Connect next to each agent the app finds (Claude
Code, Claude Desktop, Cursor, Grok, OpenCode, Goose, Hermes, Muse). Only the
manual's own entry is added or removed. Before the app first changes a file,
it keeps a copy beside it; a JSON file is written back in two-space layout.
Claude Code changes its own file (the app runs `claude mcp add`). The "..."
menu has Remove and Copy the line. Copy for Claude, at the top, hands the same
job to Claude Code.

Any other MCP client needs the same two parts: Node by its full path (agents
start servers without your shell's PATH; `command -v node` prints it) and the
server file inside the app. For Claude Code by hand, for example:

```bash
claude mcp add --scope user personal-ops-manual -- "$(command -v node)" "/Applications/Personal Ops Manual.app/Contents/Resources/ops-manual-mcp.mjs"
```

Other clients take the same command and argument in their own settings file.

Built from source instead: `cd mcp && npm install`, then point agents at
`mcp/server.mjs`. The server finds the folder through `OPS_MANUAL_DIR` first,
then the app's setting, then the default path. Check with a `list_categories` call
from one agent.

## 3. Install the skills

- Every reader gets the reader skill (Settings, Skills, Save SKILL.md) in its
  skills folder. It tells the agent how to read the manual and how to file a
  report when it changes something.
- Only the operator gets the operator skill (Settings, Skills, Save
  OPERATOR.md), for example at `~/.claude/skills/ops-manual-operator/SKILL.md`
  for Claude Code. Never give it to the other agents.

## 4. Gather the setup into pages

The operator does this, on your request. Work from the machine, not from
memory: every fact comes from a command or a file, and the Verified line says
which. One page per thing. Categories are fixed unless you add one.

| Category | Sources to read | One page per |
|---|---|---|
| Machines | `hostname`, `sw_vers`, `sysctl hw`, `df`, `tailscale status --json` | Mac, server, phone, tablet |
| Services | `lsof -iTCP -sTCP:LISTEN`, `launchctl list`, app configs | service with a port |
| Self-hosted | your hosting dashboards, Docker, the notes you already have | hosted service |
| Automations | `~/Library/LaunchAgents/*.plist`, cron, `brew services list` | launchd job, cron job |
| Agents | each agent's config folder, `claude mcp list`, skills folders | agent (with `icon:`) |
| MCP (mine) | servers you built | server you built |
| MCP (third-party) | agent configs | server from someone else |
| Skills | your skill folders | the collection, the sync |
| Domains | registrar, DNS, hosting | domain |
| Deployments | hosting, package registries, GitHub releases | deployment target |
| Recovery | what has broken before; Time Machine, offsite scripts, config snapshots | failure scenario, backup route |
| APIs | self-hosted APIs, push services, automation platforms | endpoint or API family |
| Maintenance | recurring chores; this repo's docs | routine (weekly, monthly); how the manual works (one page) |
| GitHub | `gh repo list`, `gh release list`, PyPI, npm, Homebrew | public tool, repo |
| App Store | App Store Connect | app on the App Store |
| Accounts | your password manager's item list (names only, never secrets) | account |
| Hooks | agent hook folders | hook script |
| CLI tools | `brew list`, `~/.local/bin`, `npm ls -g` | command-line tool |

Rules while gathering:

- **Never a secret.** Tokens, keys, passwords, bearer strings stay out. Write
  where the secret lives (Keychain item, `.env` path, a separate secrets
  note). If a script has a token inline, say so on the page and tell the
  owner.
- **Unknowns are checkboxes** under `## To confirm`. The owner answers them
  later; `get_stale` with `mode: unchecked` collects them.
- **Link pages** with `[[Title]]` in a `## Related` section: agent to its MCP
  servers, service to its job and host, domain to its deployment.
- **Finish every page** with the rule and `> **Verified** YYYY-MM-DD by <how>`.
- Create each page as a file by hand, following the operator skill: its file
  name rule, its frontmatter key order and its page shape. The app only reads
  pages; it shows at once whether a new page parses (a page with no id does
  not show, and All Documents says how many could not be read).

## 5. Hand over

- Commit the repo changes (the pages live in the folder, not the repo).
- Tell the owner the open checkboxes as a short list.
- From then on, readers file changes with `report_change` and the operator
  empties `_inbox/reports.md` every session. The sidebar shows the open count
  as Inbox.
