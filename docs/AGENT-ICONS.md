# Agent icons

Glyphs the app shows next to agent pages, chosen with `icon: <name>` in a
page's frontmatter. They live in `OpsManual/Resources/Assets.xcassets/agents/`
as `agent-<name>` image sets; `AgentGlyph.known` lists the names. Trademarks
belong to their owners; the glyphs identify pages and imply no endorsement.

| icon | Source |
|---|---|
| aka | the author's own agent app, owner-supplied |
| claude | claude.ai favicon (2026-09-09) |
| claude-code | thesvg.org, claude-code/color.svg (MIT) |
| gpt | chatgpt.com favicon (2026-09-09) |
| grok | grok.com favicon (2026-09-09) |
| meta | meta.ai favicon |
| goose | goose project favicon (2026-09-09) |
| minimax | agent.minimax.io favicon (2026-09-12) |
| hermes | hermes-agent.nousresearch.com icon |
| hermes-pink | the hermes glyph recoloured pastel pink (2026-09-26), for a second Hermes agent (Kartie) |
| cursor | thesvg.org, cursor/dark.svg and light.svg (themed pair) |
| kimi | thesvg.org, kimi/color.svg and a light variant (themed pair) |
| gemini, deepseek, qwen, mistral, perplexity, copilot | @lobehub/icons-static-svg (MIT), colour variants, 2026-09-14 |
| ollama, openai, windsurf, codex, opencode | @lobehub/icons-static-svg (MIT), monochrome; themed pairs with `#1D1D1F` on light and `#F5F5F7` on dark, 2026-09-14 |
| grok-bot | the Grok Bot Mac app's own icon (`icon.icns` of /Applications/Grok Bot.app, 0.79.2), 256 px PNG, 2026-11-06 |
| codync | leepokai/Codync, `apps/desktop/resources/icon.svg` (Apache-2.0), 2026-11-06 |
| apple, elevenlabs, github, openrouter, vercel, zai | @lobehub/icons-static-svg (MIT), monochrome; themed pairs with `#1D1D1F` on light and `#F5F5F7` on dark, 2026-12-12 (account pages) |
| cloudflare | @lobehub/icons-static-svg (MIT), `cloudflare-color.svg`, 2026-12-12 |
| pypi | simple-icons (CC0), `pypi.svg`, filled with its brand blue `#3775A9`, 2026-12-12 |
| uptimerobot | uptimerobot.com `apple-touch-icon.png`, 180 px PNG, 2026-12-12 |

To add one: drop an SVG or PNG into a new `agent-<name>.imageset` with a
`Contents.json` like its neighbours, add the name to `AgentGlyph.known`, and
list it here.

Settings > Agents draws each agent with a one-color mark instead (no plate, in the
row's grey): `Assets.xcassets/marks/mark-<name>.imageset`, template SVGs copied from
the Design Ops Manual app's `Resources/BrandIcons` (claude-code, claude, cursor,
grok, opencode, goose, hermes, muse), 2026-12-12.
