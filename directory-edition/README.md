# Keepline Rescue

For the moment after an AI session deleted or overwrote your files on Windows.

It gives Claude a careful recovery routine, so it doesn't make the damage worse by recreating files or running a cleanup. Claude checks `/rewind` and git first, then points you to editor history, backups and Microsoft's Windows File Recovery, in that order. It asks before it restores anything into your project.

## Try it

- "Claude deleted src/app.ts, get it back"
- "I lost my changes after git reset --hard"
- "My project folder is gone, what can I still recover?"

Or run `/keepline-rescue:rescue-files`.

## What it contains

One skill: written instructions for Claude. No scripts, hooks, MCP servers, network requests or data collection. Claude uses its normal tools and your usual permission prompts, mostly to run git commands that read your repository.

## Limits

- It can't undo a delete by itself. Files that were never in git, an editor's history or a backup need a disk scan, which can fail.
- The steps are written for Windows. The git steps work anywhere.

## Problems and questions

If Claude doesn't pick up the skill, run `/keepline-rescue:rescue-files` yourself. For anything else, write to netburg710@gmail.com.

Made by JPwork, the maker of [Keepline](https://netburg710-sudo.github.io/keepline/), a Windows app that saves files before AI tools change them. This plugin works without it. Not affiliated with Anthropic.

MIT license.
