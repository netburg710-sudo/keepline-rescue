# Keepline Rescue

A Claude Code plugin for the moment after an AI session deleted or overwrote your files on Windows.

It gives Claude a careful recovery routine: check `/rewind` and git first, then search Claude Code's own session logs and `/rewind` backups for earlier versions of the file, then point you to editor history, backups and Microsoft's Windows File Recovery.

## Install

```
/plugin install keepline-rescue --marketplace netburg710-sudo/keepline-rescue
```

## Use it

- "Claude deleted src/app.ts, get it back"
- "I lost my changes after git reset --hard"
- "Find an earlier version of config.json"

Or run `/keepline-rescue:rescue-files`.

## What it runs and touches

- `scripts/find-file-versions.ps1`: a PowerShell script that reads the session logs in `%USERPROFILE%\.claude\projects` and the `/rewind` backups in `%USERPROFILE%\.claude\file-history`, and saves the versions it finds to a new folder, `%USERPROFILE%\rescued-files\<time>`. It doesn't change your project or overwrite files.
- Git commands that read your repository. Restoring into the project happens only after you agree.
- No network access, no telemetry, no background process, no hooks.

The recovered copies are not encrypted. If the original held passwords or keys, so do the copies. Delete the folder when you're done.

## Limits

- It finds only files that Claude Code read, wrote or edited, and only while the logs exist (30 days by default). Some copies are partial and are marked that way. Copies that come from the logs, not from a backup, are saved as UTF-8 and may have LF line ends.
- It searches for one file at a time, not for a whole folder.
- It can't undo a delete by itself. Files no session ever opened need git, a backup or a disk scan.
- The script is for Windows PowerShell 5.1 or later.

## Who makes it

JPwork, the maker of [Keepline](https://netburg710-sudo.github.io/keepline/), a Windows app that saves files before AI tools change them. This plugin works without Keepline. Not affiliated with Anthropic.

Questions or bugs: netburg710@gmail.com

MIT license.
