# Contributing to Cleartree

Thanks for helping. Cleartree is small on purpose, and every kind of help
counts: a bug report with clear steps, an idea, a fix, a translation, or a
note that something looks off in your theme.

## Issues

- **Bugs:** open a [bug report](https://github.com/shihasbacker/cleartree/issues/new/choose).
  Say what you did, what you expected and what happened, and include your
  distribution, desktop (Omarchy or another), theme, and Cleartree's version
  (`pacman -Q cleartree-git`, or the commit you built).
- **Ideas:** open a feature request and describe the problem before the
  solution. Cleartree stays clean and minimal, so a feature has to earn its
  place on screen; the best ideas often make something simpler.
- **Security problems:** please don't open an issue; see [SECURITY.md](SECURITY.md).

## Pull requests

1. Fork the repository and make a branch from `main`.
2. Make your change, with a test where it can have one.
3. Run `bin/test`, and check the app still looks right in a light and a dark
   theme.
4. Open a pull request against `main` that says what changes and why. A
   screenshot helps for anything visible.

Only Cleartree's maintainers merge into `main`, and each pull request is
reviewed first. CI builds and tests every pull request on Arch Linux; it has
to pass before a merge. Small, focused pull requests are reviewed fastest.
For something large, open an issue first so we can agree on the approach.

## Building and testing

You need git, CMake, a C++17 compiler, and Qt 6 with Qt Quick and Qt SVG.

```sh
sudo pacman -S --needed git base-devel cmake qt6-base qt6-declarative qt6-svg
bin/build          # build into build/
bin/test           # build, then run every test
bin/test -V        # the same, naming each test as it runs
build/cleartree    # run the app you built
bin/screenshots    # retake the README's screenshots after a visible change
```

The tests load the real window offscreen, run git in temporary
repositories, and check the translations, so they never touch your own
repositories or settings.

To check the frosted menus on a desktop with OpenGL, enable Qt Quick's
rendering hardware interface. The offscreen platform normally uses
software rendering and skips the blur shader.

```sh
QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl QSG_INFO=1 bin/test -V
```

Look for the OpenGL renderer in the output. The History menu test checks
the sampled area on every renderer and the shader input when blur is active.

To see the window without a display, as the tests do:

```sh
QT_QPA_PLATFORM=offscreen OMARCHY_LOOK_SCREENSHOT=shot.png OMARCHY_LOOK_SIZE=1280x800 build/cleartree
```

## How the code is laid out

- `src/backend.cpp` runs git and turns its output into what the window shows.
- `src/theme.cpp` follows the Omarchy theme, or the desktop's light or dark.
- `src/appicon.cpp` keeps the app's icon in the desktop's colors.
- `src/*.qml` is the window, one file per part of it.
- `src/i18n/*.json` holds the translations.
- `tests/cleartree_tests.cpp` holds every test.

## Style

- Match the code around your change. Comments say *why*, in plain sentences.
- Git runs with its arguments as a list, never through a shell, and anything
  that comes from a repository (file names, branch names, messages) is
  treated as untrusted: shown as plain text, passed after `--`.
- Looking at a repository never runs a program its config names, such as a
  filter, a diff driver or a signature checker. Run git through `git()` or
  `runSync()` in `src/backend.cpp`, which switch those off for commands that
  only look, and add a test beside `repositoriesCantRunTheirOwnPrograms`
  when a new command could run one.
- Every text in the window goes through `qsTr()`, and is shown as plain text
  (`textFormat: Text.PlainText`).
- Commit messages are a short sentence saying what the change does, like
  "Close a toolbar list when its button is clicked again", with more below it
  when the why isn't obvious.

## Translations

A language is one file, `src/i18n/<code>.json`, where `<code>` is the
language's code, like `de` or `pt-BR`. Copy `src/i18n/da.json`, translate each
value (the keys stay English), and add the file to `src/resources.qrc` beside
the others. A counted text has a form for each of the language's plural
categories. `bin/test` checks that every translation matches the English one,
placeholders and all.

## License

By contributing, you agree that your contribution is licensed under the
[MIT License](LICENSE), like the rest of Cleartree.
