# Security

Cleartree runs `git` on the repositories it finds and the ones you open, so
a repository you didn't make yourself, such as one unpacked from an archive,
is treated as untrusted. Finding it, opening it and reading its changes,
history and diffs never run a program its config names, and its text is
always shown as plain text.

What you ask for in a repository (commit, discard, stash, switch, fetch,
pull and push) uses its config and hooks, as `git` does in a terminal. Do
those only in a repository you trust.

## Reporting a vulnerability

Please report a security problem privately, through
[GitHub's private vulnerability reporting](https://github.com/shihasbacker/cleartree/security/advisories/new),
not in a public issue. Include what an attacker controls, what happens, and
the steps to see it.

You'll hear back within a week. Once a fix is out, the report is credited to
you if you'd like.

## Supported versions

Fixes go into `main`, which the `cleartree-git` package builds from.
