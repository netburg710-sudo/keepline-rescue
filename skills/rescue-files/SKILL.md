---
name: rescue-files
description: Recover files on Windows that an AI coding session or a shell command deleted or overwrote. Use when the user says files are gone, were deleted by rm or Remove-Item, were lost after git reset --hard or git clean, or asks to get back an earlier version of a file.
---

# Rescue deleted or overwritten files (Windows)

Goal: bring back the user's file without making things worse.

## Rules

- Until the search is done, write nothing into the damaged project. Don't recreate the lost file from memory.
- Don't run builds, installs, `git clean`, `git gc`, `git reset` or `claude purge`.
- Save every recovered copy to a separate folder. Copy it into the project only after the user has seen which version it is and agreed. Copy the file itself with `cp` or `Copy-Item`. Don't retype its text with a write tool, which can change the encoding and line ends.
- Say plainly which copies are complete and which are partial. If nothing was found, say so.
- Transcripts can hold secrets. Don't print whole files into the chat; show the path, time, size and a few lines when the user needs them to choose. For `.env` and other files that hold keys, show the names of the settings, never the values.
- Search the logs only with the script below, never with grep or by opening them. If the user doesn't approve the script, say that this step was skipped and go on.

## Steps

Ask for the file name or folder only if the conversation doesn't show it. Stop as soon as the user has what they need.

1. **Rewind.** If the file was changed by Claude's editing tools in this session, tell the user to run `/rewind` and pick **Restore code** from before the accident. It doesn't cover files that only shell commands touched, and it can discard later edits to the same files. Only the user can run it.

2. **Git.** Run `git status --short -- <path>`. For a file deleted from the working tree, read the staged copy with `git show ":<path>"`, or the committed one with `git show "HEAD:<path>"`. The path is relative to the repository root. After the user agrees, restore with `git restore -- <path>`, or `git restore --staged --worktree -- <path>` if the delete was staged. For work lost to `git reset --hard`, run `git fsck --unreachable` to list blobs that were once staged and read each with `git cat-file -p <hash>`; use `git reflog` for lost commits. Don't add `--lost-found`: it writes into `.git`.

3. **Claude Code's own copies.** Run the script. It reads Claude Code's local logs and its `/rewind` backups from all sessions, and writes only to a new folder under the user's home folder. Use the Bash tool if there is one:

   ```
   powershell -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_PLUGIN_ROOT}/scripts/find-file-versions.ps1" -Name "src/app.ts"
   ```

   Only without a Bash tool, use the PowerShell tool, which refuses a nested `powershell`:

   ```
   & "${CLAUDE_PLUGIN_ROOT}/scripts/find-file-versions.ps1" -Name "src/app.ts"
   ```

   `-Name` takes one file, not a folder. For a deleted folder, run it once for each file the user needs. Pass the full path when you know it. A short name such as `.env` matches that file in every project, and copies all of them.

   It lists versions newest first:

   - `backup`: a byte-for-byte copy that Claude Code made for `/rewind`. Prefer it when the times are close.
   - `read`, `written`, `before-edit`, `after-edit`: text from the log. Encoding and line ends may differ from the original.
   - `not-saved`: Claude proposed this text, but the write was refused, failed or has no result. It was probably never in the file.
   - `full` means the whole file. `PARTIAL` means only some lines were read.

   The file may have changed after the newest version. Pass on any `Note:` line about a later edit.

4. **Editor history.** Tell the user to open the VS Code command palette and run **Local History: Find Entry to Restore**, or in a JetBrains IDE to right-click the folder and choose **Local History > Show History**.

5. **Backups.** OneDrive's web recycle bin, **Properties > Previous Versions** on the parent folder, another PC, a deployed copy.

6. **Disk scan.** Last. Microsoft's free Windows File Recovery (`winfr`) needs a different drive for its output and can fail on SSDs. The user runs it: `winfr C: E: /regular /n \Users\NAME\path\to\folder\`.

End with what was recovered, from where, how complete it is, and what is still missing.
