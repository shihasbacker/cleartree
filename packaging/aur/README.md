# Cleartree for Arch Linux and Omarchy

For most users on x86_64, [install the latest release](../../README.md#arch-linux-and-omarchy).
To try changes before the next release, build `cleartree-git` from this
directory's [PKGBUILD](PKGBUILD).

| Package | Source | Architecture |
| --- | --- | --- |
| `cleartree` | [GitHub Releases](https://github.com/shihasbacker/cleartree/releases/latest) | x86_64 |
| `cleartree-git` | Latest commit on `main` | x86_64, aarch64 |

Both packages install the same `cleartree` command. Pacman asks to remove
the other package when you switch.

## Build and install

The development package isn't on the AUR yet. You can build it locally
without an AUR account or helper.

```sh
sudo pacman -S --needed base-devel git
git clone https://github.com/shihasbacker/cleartree.git
cd cleartree
```

From the project root, copy the recipe into a build directory and review it.

```sh
mkdir -p build/arch
cp packaging/aur/PKGBUILD build/arch/
cd build/arch
less PKGBUILD
```

Run this as your regular user. It installs missing dependencies, builds
Cleartree, runs the tests, and asks pacman to install the package.

```sh
makepkg -si
```

Launch Cleartree from your desktop or run `cleartree .` in a repository.

The recipe fetches its own copy of `main`. To test local edits, run
`bin/test` and `build/cleartree` from the project root instead.

## Update or remove

- **Release** — Repeat the [release installation](../../README.md#arch-linux-and-omarchy)
  in an empty folder.
- **Development** — Run `git pull --ff-only` from the project root. Repeat
  the steps above starting with `mkdir -p build/arch` to use the latest recipe.
- **Remove** — Run `sudo pacman -R cleartree` or `sudo pacman -R cleartree-git`,
  whichever you installed.

<details>
<summary>For maintainers · Publish to the AUR</summary>

Review recipe changes here before copying them to the separate AUR repository.
Follow the [AUR submission guidelines](https://wiki.archlinux.org/title/AUR_submission_guidelines)
and set up your SSH key first.

For the first submission, start at the root of the Cleartree checkout.

```sh
git -c init.defaultBranch=master clone ssh://aur@aur.archlinux.org/cleartree-git.git ../cleartree-git
cp packaging/aur/PKGBUILD LICENSE ../cleartree-git/
cd ../cleartree-git
makepkg -s
makepkg --printsrcinfo > .SRCINFO
git add PKGBUILD .SRCINFO LICENSE
git diff --cached
```

After the tests pass and you've reviewed the staged files, publish them.

```sh
git commit -m "Package Cleartree from the main branch"
git push -u origin master
```

For later recipe changes, rebuild and regenerate `.SRCINFO` in the existing
AUR checkout. A new application commit alone needs no AUR update. Users
get it the next time they rebuild.

</details>
