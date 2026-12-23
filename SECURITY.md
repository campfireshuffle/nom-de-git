# Security

nom-de-git decides which GitHub account your commits, keys and tokens belong to,
so security reports matter.

## Reporting a vulnerability

Please report privately through
[GitHub's private vulnerability reporting](https://github.com/campfireshuffle/nom-de-git/security/advisories/new),
not in a public issue. Include the version (`brew list --versions nom-de-git`),
what goes wrong, and steps to reproduce. Please leave out real tokens and keys.

Worth reporting: a commit, push or `gh` command that runs as the wrong account
while `ndg` shows every row matching, or a token that reaches another host.

## What it touches

- It stores no secrets. `gh` keeps your tokens, and your keys stay in `~/.ssh`.
- The `gh` wrapper reads one token from `gh` and passes it to that `gh` command in
  `GH_TOKEN`. The https helper passes it to git, for github.com only.
- It writes only in `~/.config/nom-de-git/`, and never uses the network itself.

Known limits are in [Troubleshooting and limits](docs/troubleshooting.md#limits).

## Supported versions

Only the latest release gets fixes. Upgrade with `brew upgrade nom-de-git`.
