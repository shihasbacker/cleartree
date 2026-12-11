# The AUR package

`PKGBUILD` here is the recipe for
[`cleartree-git`](https://aur.archlinux.org/packages/cleartree-git), which
builds the latest `main`. The AUR keeps its own copy in its own git
repository; this one is where changes to it are reviewed.

To try it before publishing:

```sh
cd packaging/aur
makepkg -si      # builds main from GitHub, runs the tests, installs
```

To publish a change, with an AUR account and its SSH key:

```sh
git clone ssh://aur@aur.archlinux.org/cleartree-git.git aur-cleartree-git
cp packaging/aur/PKGBUILD aur-cleartree-git/
cd aur-cleartree-git
makepkg --printsrcinfo > .SRCINFO
git add PKGBUILD .SRCINFO
git commit -m "Update to the latest recipe"
git push
```

A `-git` package needs no update for a new commit to Cleartree; users get it
the next time they rebuild.
