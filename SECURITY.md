# Security

Cleartree runs `git` on the repositories you open, so a repository you
didn't make yourself, such as one unpacked from an archive, is treated as
untrusted: its config can't make Cleartree run a program, and its text is
always shown as plain text.

## Reporting a vulnerability

Please report a security problem privately, through
[GitHub's private vulnerability reporting](https://github.com/shihasbacker/cleartree/security/advisories/new),
not in a public issue. Include what an attacker controls, what happens, and
the steps to see it.

You'll hear back within a week. Once a fix is out, the report is credited to
you if you'd like.

## Supported versions

Fixes go into `main`, which the `cleartree-git` package builds from.
