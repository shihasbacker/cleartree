# Cleartree

Cleartree is a clean, minimal git client for Linux. You pick a repository and
a branch, see what changed, read the diff and commit. It is a small native app
(C++ and Qt Quick) that runs the user's own `git`.

Read [CONTRIBUTING.md](CONTRIBUTING.md) for the build, code layout, style,
security rules and translations. This file explains what Cleartree should
feel like and how to keep it that way.

## Vision

GitHub Desktop gets one thing right: a clear view of your changes and their
diffs, with the repository and branch across the top. Linux had nothing like
it that felt calm. The git clients we tried showed too much at once. Dense
history tables, branch graphs and rows of toolbar buttons competed with the
thing you came to read: the diff.

Cleartree keeps that one view and drops the clutter:

- **The diff comes first.** Changes on the left, the diff on the right and
  the commit box underneath. Everything else supports that view.
- **Made for Omarchy.** It follows the Omarchy theme live, like Omarchy's own
  apps, and its icon is drawn in the theme's colors.
- **At home anywhere.** Off Omarchy, it follows the desktop's light or dark
  setting with Cleartree's own palettes.
- **Your git, as it is.** SSH keys, credential helpers, hooks and config work
  the same as in a terminal. Cleartree never picks a merge strategy or
  rewrites history behind your back.

When you are unsure, choose the option that leaves less on screen.

## Clean, clear, readable

- **A feature earns its place on screen.** Put occasional actions in the ⋯
  menu, the right-click menu, Settings or a shortcut. Avoid adding toolbar
  buttons, panels or permanent badges. A good change often removes something.
- **One focus per view.** Changes and History each have one job. Don't add a
  graph, dashboard or second sidebar.
- **Quiet by default.** Use the foreground color for what you read and
  `Format.muted` or `Format.subtle` for secondary details. Use the accent for
  the selected item and the main action, not for decoration. Keep bold text
  rare.
- **Plain words.** Labels are short verbs, such as Push, Mark resolved or
  Undo commit. Messages say what happened and what to do next, in a sentence
  or two. Keep Git's own error text where the user may need it.
- **Ask before anything hard to reverse.** Push, publish, discard (which goes
  to the Trash) and undo commit ask first, and Escape cancels.
- **It works when narrow.** Check the smallest window. When space runs out,
  layouts should fall back, for example from split to unified diffs, instead
  of clipping or overlapping.
- **Keyboard first.** Every main action has a shortcut, listed in the README
  and the shortcuts dialog.

## Colors and themes

All colors come from the `theme` object in `src/theme.cpp`. Cleartree must
look right in two places.

1. **Any Omarchy theme.** Cleartree reads the palette in
   `~/.local/state/omarchy/current` and follows theme changes live. Corners
   follow Hyprland's rounding through `theme.radius`, which is 0 off Hyprland.
   The palette's light or dark mode sets `theme.light`.
2. **Cleartree's own palettes.** `builtInColors()` in `src/theme.cpp`
   provides a dark and a light palette. Cleartree uses them off Omarchy, or
   when Settings → Appearance forces Light or Dark and the Omarchy theme does
   not match. These are Cleartree's own colors: a blue accent with neutral
   surfaces. Keep both palettes and the same color keys when you change them.

Rules for QML:

- Use `theme.accent`, `theme.background`, `theme.foreground` and
  `theme.colors.<key>` (`red`, `green`, `yellow`, `orange`, `blue`, `magenta`,
  `cyan`, `muted`, `selection`). Put text on the accent in
  `theme.accentForeground`.
- Build surfaces, borders, hover states and selection from `src/Format.js`
  (`panel`, `chrome`, `border`, `hover`, `selected`, `tint` and `mix`). Don't
  pick new hex values.
- Use a hex literal only as a fallback, such as
  `theme.colors.red || "#f7768e"`, and match `fallbackColors()` in
  `src/theme.cpp`.
- Keep color meanings consistent. Green means added, red means removed or
  dangerous, yellow means modified, blue means renamed and magenta means
  conflicted, as in `StatusBadge.qml`.
- Use `Format.tint` for soft fills so they work on light and dark
  backgrounds.

Before you finish a visible change, check it in:

- Cleartree's own light and dark palettes, using Settings → Appearance.
- At least one dark and one light Omarchy theme, such as Tokyo Night and
  Catppuccin Latte.

Capture the window without a display with:

```sh
QT_QPA_PLATFORM=offscreen OMARCHY_LOOK_SCREENSHOT=shot.png OMARCHY_LOOK_SIZE=1280x800 build/cleartree
```

## README screenshots

The README's screenshots are the first thing people see on GitHub, so they
must match the app. When a pull request visibly changes the window, retake
them in that same pull request. Visible changes include the toolbar, tabs,
file list, diff, History, commit box, spacing or colors.

```sh
bin/screenshots
```

The script builds a sample repository, captures every image offscreen and
replaces the images in `docs/screenshots`. It names each image with today's
date and updates the README links to match, because GitHub caches README
images by URL. If you retake them twice on the same day, pass a new tag, for
example `bin/screenshots 20261213b`. Look at every image before committing.
If the change adds a view the README should show, add it to the script.

## Working on the code

- Build with `bin/build`. Run every test with `bin/test`, or `bin/test -V` to
  show each test name. The tests run the real window offscreen against
  temporary repositories. Add a test for each new behavior.
- Each new string goes through `qsTr()`, appears as plain text and is added
  to `src/i18n/en.json` and every other catalog. `bin/test` checks the
  catalogs.
- Pass Git arguments as a list, never through a shell. Treat file names,
  branch names and messages from a repository as untrusted.
- Update the README's Features and shortcuts sections when behavior changes.
- Commit messages are short sentences that say what the change does, for
  example "Close a toolbar list when its button is clicked again". Leave out
  AI attribution and co-author trailers.
