# Examples

Each one is a change to `~/.config/nom-de-git/config.toml`, followed by
`ndg apply`. Accounts are shortened to the lines that matter.

## A personal project inside your work folder

The nearest folder wins, so list the inner one under the other account:

```toml
[personal]
folders = ["~/work/blog"]

[work]
folders = ["~/work"]
```

## Several folders, or several clients

```toml
[work]
folders = ["~/work", "~/src/acme"]

[client]
folders = ["~/clients/initech"]
```

## One GitHub login, two emails

For open source under its own address, make a second account with the same login:

```toml
[personal]
github = "alice"
email  = "alice@home.example"

[oss]
github  = "alice"
email   = "alice@oss.example"
folders = ["~/oss"]
key     = "~/.ssh/nom-de-git-personal"
```

GitHub takes each key once, so the two share one with `key`.

## Keep the key in 1Password or another agent

Save only the public key, at `~/.ssh/nom-de-git-work.pub`. The private key stays
in the agent:

- **Pushes:** git's SSH finds the agent as it does today, through
  `SSH_AUTH_SOCK` or an `IdentityAgent` line in your `~/.ssh/config`.
- **Signing:** needs `SSH_AUTH_SOCK` set to the agent's socket.

## Your own SSH command

```toml
[work]
ssh_command = "ssh -i ~/.ssh/special -o IdentitiesOnly=yes"
```

It replaces everything nom-de-git would do for SSH in that account.

## Private Homebrew taps

`brew update` pulls taps with git. List a private tap's owner under the account
that can read it:

```toml
[work]
folders = ["~/work", "/opt/homebrew/Library/Taps/acme"]
```

`brew fetch` of a private formula clones into `$(brew --cache)/NAME--git`. List
that folder too, written out in full: `~/Library/Caches/Homebrew/NAME--git` on
macOS, `~/.cache/Homebrew/NAME--git` on Linux. Homebrew's sandbox may block the
keychain, so Homebrew passes `HOMEBREW_GITHUB_API_TOKEN` if set, otherwise the
token of `gh`'s active account. It must belong to the folder's account: read
access is not enough. Private https submodules get no token from Homebrew.

If `HOMEBREW_SSH_CONFIG_PATH` is set, Homebrew picks its own key instead: unset it.

## GitHub Enterprise

nom-de-git manages github.com. When `GH_HOST` is set, it steps aside and `gh` uses
its own login for that host. Set it per folder, for example with
[direnv](https://direnv.net):

```sh
# ~/work/ghe/.envrc
export GH_HOST=acme.ghe.com
```

Always do this for `*.ghe.com` repos: without it, `gh` gets your github.com token
there. [Issue #1](https://github.com/campfireshuffle/nom-de-git/issues/1) tracks the
change in `gh` that would remove this step.

## Check before you push

`ndg` exits 0 when every row matches, 1 when one differs and 2 when the config is
refused, so a script or a git hook can use it:

```sh
ndg > /dev/null || { ndg; exit 1; }
```

Piped, it always prints the full table, separated by tabs. This lists only the rows that differ:

```sh
ndg | awk -F'\t' 'NR>1 && $2!=$3'
```
