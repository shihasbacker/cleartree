# Cleartree

**A clean, minimal git client for Linux.** Pick a repository and a branch,
see what changed, read the diff, commit. Nothing else gets in the way.

![Cleartree's changes view in five Omarchy themes: Tokyo Night, Catppuccin Latte, Gruvbox, Rosé Pine and Everforest](docs/screenshots/omarchy-themes-20261213.png)

## Why Cleartree

GitHub Desktop gets one thing very right: a clear view of your changes and
their diffs, with the repository and branch across the top. On Linux we
looked for something like it and didn't find one we liked. The git clients
we tried showed too much at once: panels, toolbars and graphs competing with
the one thing you came to read, the diff.

Cleartree keeps that one view and leaves out the clutter. It is a small
native app (C++ and Qt Quick) that runs your own `git`, follows your
desktop's look, and stays out of the way.

- **Clean and minimal.** Changes on the left, the diff on the right, a
  commit box underneath. Settings fit on one screen.
- **Made for Omarchy.** Cleartree follows the [Omarchy](https://omarchy.org)
  theme live, whichever one you pick, and its icon is drawn in the theme's
  colors by Omarchy's icon set, like Omarchy's own apps.
- **At home on any Linux desktop.** Elsewhere it follows your desktop's light
  or dark preference, with palettes of its own.
- **Your git, as it is.** SSH keys, `~/.ssh/config`, credential helpers and
  hooks work exactly as they do in a terminal.

## Features

- **Changes:** every changed file, with a tick for whether the next commit
  takes it. Write a summary and a description, and commit only what is
  ticked. Right-click a file, or use ⋯ for all of them, to stash or discard.
  Discarded files go to the Trash first, so they can be brought back.
  Cleartree remembers unfinished messages locally for each branch and
  worktree, even after you quit. A successful commit clears its draft.
  Double-click a changed file to open the working copy in your editor.
  Terminal editors open in a terminal.
- **Conflicts** — Pick a file in the push or publish dialog, edit and save
  it, then choose Mark resolved. Confirm to stage just that file. Git checks
  for leftover conflict markers. Finish the merge or other operation before
  pushing.
- **Diff layout** — Use the buttons above the diff or Ctrl+Shift+D to compare
  old and new lines side by side. Narrow panes switch back to unified view
  until there is room for both columns.
- **History:** pick a commit to see its message, files and diffs. Press
  Ctrl+F to search the branch by message, author or commit ID. Cleartree
  shows the newest 500 matches. Escape clears the search. With a clean
  working tree and no search active, the Changes tab links to the last
  three commits.
- **Undo commit** — In History, select the latest unpushed commit and choose
  Undo commit. The branch moves back one commit. Files and staging stay
  intact, and the message becomes your draft if you have none. This is
  available for single-parent commits outside ongoing Git operations.
  Cleartree checks locally known remote branches. Fetch first to update them.
- **Stashes:** listed above the commit box; pick one to see its files and
  diffs, then restore it or delete it.
- **Branches:** switch, create, or check out a remote branch. A branch already
  checked out in another worktree opens that worktree instead.
- **Worktrees:** each repository's worktrees are listed under it, and the
  toolbar names the worktree you're in.
- **Remote:** one button that fetches, pulls, pushes or publishes the branch,
  whichever comes next, and says when the repository last fetched.
  Publishing and pushing ask for confirmation. Review opens the latest
  commit in History. Escape cancels. If the remote has moved on, fetch to
  see whether a pull is enough or the branches have diverged.
- **Repositories:** Cleartree finds the repositories in the folders you
  choose, groups the ones on GitHub by owner, and marks the ones with
  uncommitted changes (●), commits to push (↑) or commits to pull (↓).
  Pin a GitHub repository to move it to the top of its owner's group.
  Pin a local repository to keep it visible when you choose Show fewer.
  Right-click the repository or worktree in the toolbar to open its folder
  in your editor or terminal. Use ⋯ in the repository list for another folder.
- **Copy names and paths:** right-click the current branch or use the copy
  button in the branch list. Right-click a file or use the copy button in
  the diff header to copy a relative or full path.
- **Clone from URL:** paste an HTTPS or SSH URL, choose a folder, and
  Cleartree clones it and opens it.
- **Keyboard first:** everything above has a shortcut (see below).

Git is never left waiting for a password: a remote that asks for one fails
with a note to sign in once from a terminal.

![The history of a branch](docs/screenshots/history-20261213.png)

### Light and dark

On any desktop, Cleartree follows your light or dark preference, or the one
you pick in Settings:

![Cleartree in its light theme](docs/screenshots/changes-light-20261213.png)

![Cleartree in its dark theme](docs/screenshots/changes-dark-20261213.png)

### Omarchy themes

Cleartree reads the Omarchy theme's palette and switches with it, live, in
the window and in the app launcher, as the screenshot at the top shows.
Under Omarchy, Cleartree adds its icon to the papercraft icon set
(`~/.config/omarchy/icons/papercraft/cleartree.svg.tpl`), and Omarchy draws
it in every theme's colors, even while Cleartree is closed. Settings → Light
or Dark overrides the theme's brightness for the window only.

## Install

### Arch Linux and Omarchy (AUR)

Cleartree is packaged on the AUR as
[`cleartree-git`](https://aur.archlinux.org/packages/cleartree-git), built
from the latest `main`:

```sh
yay -S cleartree-git      # or: paru -S cleartree-git
```

Without an AUR helper:

```sh
git clone https://aur.archlinux.org/cleartree-git.git
cd cleartree-git
makepkg -si
```

The package's recipe is kept in this repository too, in
[`packaging/aur`](packaging/aur/PKGBUILD).

### From source

You need git 2.44 or later, CMake, a C++17 compiler, and Qt 6 with Qt Quick and Qt SVG.

```sh
# Arch Linux
sudo pacman -S --needed git base-devel cmake qt6-base qt6-declarative qt6-svg

git clone https://github.com/shihasbacker/cleartree.git
cd cleartree
bin/test                                  # build and run the tests
cmake --install build --prefix ~/.local   # put it in the app launcher
```

Then open Cleartree from your launcher, or run `cleartree`.
`cleartree <folder>` opens that repository; otherwise it opens the last one.

## Getting started

The first time it opens, Cleartree asks for a folder that holds your git
repositories, or for a repository to clone. Add more folders, or clone more
repositories, in Settings (the gear in the top right, or Ctrl+,).

## Shortcuts

| Keys | Action |
| --- | --- |
| Ctrl+T | Choose a repository |
| Ctrl+B | Choose a branch |
| Ctrl+Shift+N | New branch |
| Ctrl+E | Choose a worktree |
| Ctrl+1 / Ctrl+2 | Changes / History |
| Ctrl+F | Search commit history |
| Ctrl+Shift+D | Switch between unified and side-by-side diffs |
| ↑ ↓ | Move through files or commits |
| Space | Tick or untick the file for the commit |
| Ctrl+Enter | Commit |
| Ctrl+Shift+S | Stash all changes |
| Ctrl+Shift+Backspace | Discard all changes (asks first) |
| Ctrl+Shift+T | Fetch |
| Ctrl+Shift+P | Pull |
| Ctrl+P | Push or publish the branch (asks first) |
| F5 | Refresh |
| Shift+F5 | Look for repositories again |
| Ctrl+, | Settings |
| F1 or Ctrl+? | Show or hide the shortcuts |
| Ctrl+Q | Quit |

Drag the lines between the toolbar buttons and between the panes to resize
them; Cleartree remembers where they were.

## Languages

Cleartree follows Omarchy's language, and comes in English and Danish. A new
language is one file in [`src/i18n`](src/i18n); see
[CONTRIBUTING.md](CONTRIBUTING.md#translations).

## Contributing

Everyone is welcome: bug reports, ideas, fixes, translations and design
feedback all help. Open an [issue](https://github.com/shihasbacker/cleartree/issues)
to report a bug or suggest something, or a
[pull request](https://github.com/shihasbacker/cleartree/pulls) to change
something. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to build, test,
and send a change.

Cleartree's maintainers review every pull request before it is merged into
`main`. If you find a security problem, please report it privately as
[SECURITY.md](SECURITY.md) explains, not in an issue.

## License

Cleartree is free software under the [MIT License](LICENSE): use it, change
it, and share it. It started from the Omarchy app templates, which are MIT
too.
