---
name: rescue-files
description: Recover files on Windows that an AI coding session or a shell command deleted or overwrote. Use when the user says files are gone, were deleted by rm or Remove-Item, were lost after git reset --hard or git clean, or asks to get back an earlier version of a file.
---

# Rescue deleted or overwritten files (Windows)

Goal: bring back the user's file without making things worse.

## Rules

- Until the search is done, write nothing into the damaged project. Don't recreate the lost file from memory.
- Don't run builds, installs, `git clean`, `git gc`, `git reset` or `claude purge`.
- Put a recovered copy in a separate folder first. Copy it into the project only after the user has seen which version it is and agreed. Copy the file itself with `cp` or `Copy-Item`. Don't retype its text, which can change the encoding and line ends.
- Say plainly which copies are complete and which are partial. If nothing was found, say so.
- Don't print whole files into the chat. Show the path, time, size and a few lines when the user needs them to choose.

## Steps

Ask for the file name or folder only if the conversation doesn't show it. Stop as soon as the user has what they need.

1. **Rewind.** If the file was changed by Claude's editing tools in this session, tell the user to run `/rewind` and pick **Restore code** from before the accident. It doesn't cover files that only shell commands touched, and it can discard later edits to the same files. Only the user can run it.

2. **Git, deleted files.** Run `git status --short -- <path>`. Read the staged copy with `git show ":<path>"`, or the committed one with `git show "HEAD:<path>"`. The path is relative to the repository root. After the user agrees, restore with `git restore -- <path>`, or `git restore --staged --worktree -- <path>` if the delete was staged. Both replace the current files at that path, so name only what was lost.

3. **Git, work lost to `git reset --hard`.** Anything that was ever staged may still be in the repository. Run `git fsck --unreachable` to list the blobs and read each with `git cat-file -p <hash>`. Don't add `--lost-found`: it writes into `.git`. For lost commits, use `git reflog`. Untracked files removed by `git clean`, and ignored files, were never in git.

4. **Editor history.** Tell the user to open the VS Code command palette and run **Local History: Find Entry to Restore**, or in a JetBrains IDE to right-click the folder and choose **Local History > Show History**.

5. **Backups.** OneDrive's web recycle bin, **Properties > Previous Versions** on the parent folder, a git remote, another PC, a deployed copy.

6. **Disk scan.** Last. Microsoft's free Windows File Recovery (`winfr`, from the Microsoft Store) needs a different drive for its output and can fail on SSDs. The user runs it: `winfr C: E: /regular /n \Users\NAME\path\to\folder\`.

End with what was recovered, from where, how complete it is, and what is still missing.
