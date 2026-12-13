# Cleartree

**A native Git client for Linux.** Review your changes, choose which files
to commit, and write the message with the diff still in view.

![Cleartree in five Omarchy themes, from Tokyo Night to Everforest](docs/screenshots/omarchy-themes-20261213.png)

[Install](#install) · [How it works](#how-it-works) · [Features](#features) · [Shortcuts](#shortcuts)

## Why Cleartree?

We liked how easy it was to review changes in GitHub Desktop and wanted
that simplicity on Linux. Cleartree gives the diff most of the window.
Your repository, branch, changed files, and commit message stay in sight.

Cleartree runs your installed Git, so you can switch between the app and
your terminal in the same working directory. No GitHub account is required.

## Install

### Arch Linux and Omarchy

On x86_64, download the `.pkg.tar.zst` file and `SHA256SUMS` from the
[latest release](https://github.com/shihasbacker/cleartree/releases/latest)
into an empty folder. You can also use the GitHub CLI in that folder.

```sh
gh release download --repo shihasbacker/cleartree \
  -p 'cleartree-*-x86_64.pkg.tar.zst' -p SHA256SUMS
```

The package is unsigned. Check the download against the published checksum,
then install it with pacman.

```sh
sha256sum --check --ignore-missing SHA256SUMS &&
  sudo pacman -U ./cleartree-*-x86_64.pkg.tar.zst
```

To try the latest changes on x86_64 or aarch64, follow the
[development package guide](packaging/aur/README.md). The package isn't
on the AUR yet.

<details>
<summary>Build from source on Linux</summary>

You'll need Git 2.44 or later, CMake 3.21 or later, a C++17 compiler, and
Qt 6 with Qt Quick, Quick Controls, Qt Test, and SVG support.

```sh
# Install dependencies on Arch Linux
sudo pacman -S --needed git base-devel cmake qt6-base qt6-declarative qt6-svg
```

Build, test, and install for your user account.

```sh
git clone https://github.com/shihasbacker/cleartree.git
cd cleartree
bin/test && cmake --install build --prefix ~/.local
```

</details>

## How it works

1. **Open a repository.** Run `cleartree .` in a repository, or launch the
   app and choose **Local folder** or **Clone from URL**.
2. **Review the diff.** Check the branch at the top. Select a file in
   **Changes** to see what changed. Double-click to edit it.
3. **Commit locally.** Uncheck files you want to leave for later. Write a
   summary and press Ctrl+Enter.
4. **Push when ready.** Press Ctrl+P to review and confirm a push or
   publish the branch. Escape cancels.

**Cleartree commits whole files.** If you staged only some lines in a
terminal, checking that file includes its unstaged edits too. Unchecked
files keep their existing staging.

![The Changes view showing the diff for src/build.js in Lantern](docs/screenshots/changes-dark-20261213.png)

## Features

- **Diffs** — Switch between unified and side-by-side views.
- **History** — Search by message, author, or commit ID and inspect each diff.
- **Undo** — Undo the latest unpushed commit and keep your changes.
- **Branches and worktrees** — Switch checkouts and keep a draft for each.
- **Stashes** — Set changes aside and preview them before restoring.
- **Conflicts** — Git checks for leftover markers when you mark a file resolved.
- **Remotes** — Fetch, pull, and push using your existing Git credentials.

![A selected commit in History with its message, files, and diff](docs/screenshots/history-20261213.png)

When you browse a repository, Cleartree disables external programs named
in its Git configuration. Actions such as committing or fetching can run
configured programs or hooks. [Only take those actions in repositories you trust.](SECURITY.md)

## Appearance

On [Omarchy](https://omarchy.org), the window and launcher icon follow
your theme live. On other desktops, Cleartree follows the system's light
or dark setting. Change the window theme in **Settings → Appearance**.

![Cleartree's Changes view in light mode](docs/screenshots/changes-light-20261213.png)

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
| Space | Include or exclude the selected file |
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

## Contributing

[Report a bug or suggest a feature](https://github.com/shihasbacker/cleartree/issues/new/choose),
[contribute code](CONTRIBUTING.md), or [add a translation](CONTRIBUTING.md#translations).
Cleartree currently supports English and Danish.

Please [report security problems privately](SECURITY.md#reporting-a-vulnerability).

## License

[MIT](LICENSE). Cleartree started from the MIT-licensed Omarchy app templates.
