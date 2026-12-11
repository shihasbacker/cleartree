# Branchyard

![Branchyard showing a changed file's diff](docs/screenshot.png)

A window onto your git repositories, laid out like GitHub Desktop: pick a
repository and a branch across the top, see what changed on the left, and
the diff on the right. It finds every repository under `~/Documents` and
lists the ones on GitHub, grouped by owner, with each one's worktrees under
it; **Show more** reveals the rest, and the pin keeps one in the list. It
marks the ones with uncommitted changes (●), commits to push (↑) or commits
to pull (↓). In a worktree, the toolbar names the repository, and the worktree
beside it.

- **Changes:** every changed file, with a tick for whether the next commit
  takes it. Write a summary and a description, and commit only what is ticked.
  Right-click a file, or use ⋯ for all of them, to stash or discard. Discarded
  files go to the Trash first, so they can be brought back.
- **Stashes:** listed above the commit box; pick one to see its files and
  diffs, then restore it or delete it.
- **History:** the branch's commits, newest first, the ones not pushed yet
  marked; pick one to see its message, its files and their diffs.
- **Branches:** switch, create, or check out a remote branch. A branch already
  checked out in another worktree opens that worktree instead.
- **Remote:** one button that fetches, pulls, pushes or publishes the branch,
  whichever comes next, and says when the repository last fetched.

Drag the lines between the toolbar buttons and between the panes to resize
them; Branchyard remembers where they were.

Branchyard runs your own `git`, so SSH keys, `~/.ssh/config`, credential
helpers and hooks work exactly as they do in a terminal. Git is never left
waiting for a password: a remote that asks for one fails with a note to sign
in once from a terminal.

`branchyard <folder>` opens that repository; otherwise it opens the last one.

## Shortcuts

| Keys | Action |
| --- | --- |
| Ctrl+T | Choose a repository |
| Ctrl+B | Choose a branch |
| Ctrl+Shift+N | New branch |
| Ctrl+1 / Ctrl+2 | Changes / History |
| ↑ ↓ | Move through files or commits |
| Space | Tick or untick the file for the commit |
| Ctrl+Enter | Commit |
| Ctrl+Shift+S | Stash all changes |
| Ctrl+Shift+Backspace | Discard all changes (asks first) |
| Ctrl+E | Choose a worktree |
| Ctrl+Shift+T | Fetch |
| Ctrl+Shift+P | Pull |
| Ctrl+P | Push |
| F5 | Refresh |
| Shift+F5 | Look for repositories again |
| F1 or Ctrl+? | Show or hide the shortcuts |
| Ctrl+Q | Quit |

## Build

```sh
bin/test                                  # build and run the tests
cmake --install build --prefix ~/.local   # put it in the app launcher
```
