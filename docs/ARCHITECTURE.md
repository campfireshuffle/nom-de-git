# Architecture

nom-de-git is one Go binary, `ndg`. `ndg apply` turns your config into files that git and `gh` read
by themselves; nothing runs in the background. It never edits a file you wrote and never changes what
`gh` stores.

```mermaid
flowchart LR
  C[config.toml] -->|ndg apply| G["gitconfig + one file per account"]
  C -->|ndg apply| P[places]
  G -->|"include line in ~/.gitconfig"| git[git: name, email, signing, SSH key, https token]
  P --> W["ndg, run as gh or by git"]
  W -->|asks for the token| gh[the real gh]
  git -->|https login| W
```

A tag like [s02] names the spike in `verification/spikes/` that proves the sentence; [mac-a] names a
case of `verification/macos/run.sh`. How to run them is in [CONTRIBUTING.md](../CONTRIBUTING.md). User
guides are in [docs/](.).

## Surface

### Commands

- `ndg`: print what applies here. It writes nothing [s17].
- `ndg apply`: regenerate nom-de-git's files from your config. It prints nothing [s18].

### Files it writes

Only `apply` writes, and only in `~/.config/nom-de-git/` [s18]:

- `gitconfig`, `places`, and per account a `<label>.gitconfig` and (without `ssh_command`) a `<label>.ssh_config`.
- `bin/gh` and `ndg`: links to `ndg` as you ran it, so that `gh` and git's logins run through it, also after a Homebrew upgrade [mac-d].

### Edits to your files

None. You add these two yourself:

- At the very end of `~/.gitconfig`: the include line.
- In your shell's startup file: `~/.config/nom-de-git/bin` first on `PATH`, after Homebrew's `brew shellenv` [mac-c].

### Things you must remember

- Run `ndg apply` after you edit the config.

### Parts that run

- git, reading the generated settings.
- The `gh` wrapper, each time `gh` runs.

## Order of settings

The include line goes last in `~/.gitconfig`: a value after it wins silently [s03].
`~/.config/git/config` will not do: `~/.gitconfig` beats it [s04]. The credential block `gh` writes
must stay above the line [s05].

## The config

```toml
default = "personal"

[personal]
github = "alice"
name   = "Alice Example"
email  = "1111+alice@users.noreply.github.com"

[work]
github  = "bob"
name    = "Bob Example"
email   = "bob@acme.example"
folders = ["~/work"]
```

- **The header** is a label you choose: lower-case letters, digits, `-`, `_`; none is reserved [s19]. **`github`** is the login you gave `gh auth login`. Two blocks may share one, for a work email in `~/work` [s22].
- **`default`** is the account wherever no folder is listed. The order of blocks and entries means nothing [s01].
- **`folders`** entries start with `~/` or `/`. Each means that folder and everything under it. No patterns: every character is taken as typed, and a link means the folder behind it [s01].
- **`key`** names the account's key file; without it, `~/.ssh/nom-de-git-<label>`, so a renamed label looks for a new file. Its `.pub` signs commits [s09]. **`ssh_command`** replaces the command git runs for SSH; that account signs with `~/.ssh/nom-de-git-<label>.pub` [s09]. Set one or the other [s19].

A config wrong anywhere is refused whole, by both commands: exit code 2, empty stdout, one stderr
line such as `ndg: config.toml line 12: unknown key color in [work]`, no file changed.
Refused: an unknown or repeated key or label, a wrong type, a missing `default`, `github`, `name` or
`email`, a `github` that is not a GitHub login, `ssh_command` with `key`, a folder that is relative
or has a backslash or control character, one folder under two accounts [s19].

## How an account is picked

It is a path search. Start at the folder you are in. If an account lists it, that is the identity.
Otherwise go up one folder and look again. At the top, the default [s02].

For a repo the search starts where its `.git` lives, so a worktree keeps its repo's account [s01].
No folder holds a marker file [s02]. Nothing else picks: not a remote, not a flag [s01][s11]. It
already holds during `git clone` [s01], and for a place reached by its real path git, the `gh`
wrapper and the report agree [s02]. On macOS the real path has each folder's letter case as on disk:
`cd ~/WORK` into `work` is work's folder, and a listed `~/Work` means `work` [mac-a].

A repo on another host gets its folder's account too, and its SSH stays as it was: the account's
key is offered to `github.com` only [s08].

## What `apply` generates

- **`gitconfig`**: the path search as git rules: the default, then the listed folders shallow to deep, since git lets the last match win [s02]. **`places`**: the same folders as a list, for the wrapper and the report [s20].
- **`<label>.gitconfig`**: the same full set of keys for every account, so nothing of the default shows through [s09]: name, email, signing; the SSH command, `ssh -F <label>.ssh_config`; a credential helper, which is ndg itself by its full path. It asks `gh` for this account's github.com token. When `gh` has none, as in a sandbox that blocks the keychain, a set `GH_TOKEN` will do if GitHub says it is this account's [s07]; `gh` asks `api.github.com`, without your `gh` config and with a 10 s limit. Otherwise it hands git nothing. It works whatever `PATH` git was started with: ndg looks for `gh` there, then beside itself, then where `gh` usually is [s07]. macOS's `osxkeychain` helper is never asked for `github.com` [mac-b].
- **`<label>.ssh_config`**: the account's key for `github.com`, no shared connection there (`ControlPath none`, since a shared one would carry the other account), then your own `~/.ssh/config` [s08].

A refused config leaves the earlier files byte for byte. A second run changes no byte. An account
you removed loses its files. `apply` makes no key and touches neither `~/.gitconfig`, `~/.ssh` nor
`gh`'s store [s18]. Nor does git asking for an https token, or an ssh fetch [s13].

## `gh`

The wrapper runs the real `gh` with the place's account's github.com token in `GH_TOKEN` and changes
nothing `gh` stores [s06]. It finds the place by the same search, over `places`, so your include
line does not matter to it; before the first `apply` it passes `gh` through untouched [s20]. It
reads nothing else: not `-R`, not `GH_REPO`, not a link, not an `owner/name`. A command that names
another account's repo still runs as where you are [s11].

It finds the real `gh` without calling itself and adds no token to `gh auth …` or when `GH_TOKEN`,
`GITHUB_TOKEN` [s10] or `GH_HOST` [s06] is set. When the account is not logged in it
stops and runs nothing [s10]. It writes nothing [s12].

All nom-de-git ever prints on stderr, one line each [s23]: a refused config; `ndg: cannot
read …` (the config or a generated file); `ndg: cannot write in …` (`apply`); `ndg: gh has no token for bob: …` with `gh`'s
reason, and `ndg: cannot find gh` (the wrapper and the https helper). When `gh` is there but has no token, and
the helper cannot use a set `GH_TOKEN`, its line ends `…; GH_TOKEN is alice's` or
`…; GH_TOKEN could not be checked with GitHub` [s07].

## What `ndg` prints

One table [s14]. Line 1: `account`, the label, the folder the search stopped at (or `default`). Then
per channel: its name, what your config expects, what will really be used here [s14]. One TAB
between fields. In a clean repo [s16]:

```
account	work	/home/you/work
name	Bob Example	Bob Example
email	bob@acme.example	bob@acme.example
signing	/home/you/.ssh/nom-de-git-work.pub	/home/you/.ssh/nom-de-git-work.pub
ssh	ssh -F /home/you/.config/nom-de-git/work.ssh_config	ssh -F /home/you/.config/nom-de-git/work.ssh_config
https	ndg	ndg
gh	bob	bob
```

With a `user.email` set in that repo, exit code 1:

```
account	work	/home/you/work
name	Bob Example	Bob Example
email	bob@acme.example	old@personal.example
signing	/home/you/.ssh/nom-de-git-work.pub	/home/you/.ssh/nom-de-git-work.pub
ssh	ssh -F /home/you/.config/nom-de-git/work.ssh_config	ssh -F /home/you/.config/nom-de-git/work.ssh_config
https	ndg	ndg
gh	bob	bob
```

Outside a repo [s15][mac-e]:

```
account	work	/home/you/work
gh	bob	bob
```

Other values: `name` and `email` show `author / committer` when the two differ; `signing` shows
`off`, or `none` for a missing key file; `gh` shows `none` where nom-de-git hands `gh`
nothing, `token` for a set `GH_TOKEN` or `GITHUB_TOKEN`, and `GH_HOST` for a set `GH_HOST`. With both set, `token`. `https` shows whose
credential helper git asks first for github.com: `ndg`, `other` or `none`; or `no gh`, when other
programs could not reach `gh` through it; `outdated`, after an upgrade without `ndg apply`; or `ndg for LOGIN`, when git picked another account [s02][s14][s24].

The `gh` row is the account nom-de-git hands `gh` here [s20]; a logged-out account shows when `gh` is
used [s10]. The report runs no `gh` [s17], credential helper or askpass program; it never prompts [s21].

On a terminal, one line says it when all rows match: `work: bob, bob@acme.example  ✓`. Otherwise come
the table, padded, actual in green or red, and what to do about each difference [s24]. Piped, or with
`NO_COLOR` set, it is always the plain table: `awk -F'\t' 'NR>1 && $2!=$3'` lists what differs [s14].
Exit code 0: all equal. 1: one differs. 2: config refused [s17].

## Limits

- Nothing compares or reports at commit or push; on https, git asks `gh` for the token and the wrapper answers. Only `ndg` shows a difference.
- Git also matches a listed folder against the path as typed: a repo entered through a link inside a listed folder gets that folder's account that way. `ndg` there shows rows that differ, and `gh` follows the real path's account [s02].
- Move a repo to another folder and its account changes.
- `gh repo clone acme/x` typed outside work's folders runs as the default [s11].
- Programs that skip the wrapper (a full path to `gh`, no shell startup file) get `gh`'s own active account.
- `GIT_SSH_COMMAND` beats the account's SSH command. Homebrew, with `HOMEBREW_SSH_CONFIG_PATH`, sets it for its own git runs; `ndg` cannot see that [s14].
- Keys your own ssh config offers `github.com` or every host are offered too, after the account's [s08].
- A remote through a host alias of yours (`git@github-work:…`) keeps the alias's key [s08].
- Gists cloned with git get `gh`'s active account.
- SSO organisations need each key authorised in GitHub's settings.
- The `https` row says whose helper git asks, not which account it answers for.
- Set `GH_HOST` in `*.ghe.com` repos: otherwise `gh` gets the github.com token.
- `GH_HOST` set in your shell's startup file, even to `github.com`, turns the wrapper off everywhere; the `gh` row shows `GH_HOST`.
- Checking `GH_TOKEN` needs GitHub's API and a user's token: it fails offline, when rate-limited, and with app or GitHub Actions tokens. `GITHUB_TOKEN` is not looked at.
- GitHub.com only.

## Not proven here

The spikes run git 2.52, gh 2.83 and OpenSSH 10.2 in a Linux container with no network, against the
`ndg` binary. The macOS cases run on GitHub's macOS 26.7 runner (arm64) with Apple's git 2.50,
Homebrew's git 2.56, gh 2.107, zsh 5.9 and bash 3.2. Not covered:

- anything that talks to GitHub: logging in, registering a key, SSO;
- macOS on Intel, apps started from the Dock, fish there;
- a real SSH connection: the spikes check the command git runs and what ssh would offer;
- the `PATH` line on Linux: the spikes put the wrapper on `PATH` by hand.
