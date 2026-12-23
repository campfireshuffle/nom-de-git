# nom-de-git

One GitHub account per folder, for people with several accounts on one machine.

You list folders per account in one small file. In every repo under those folders, git uses that
account's name, email, signing key, SSH key and https token, and `gh` runs as that account.
Everywhere else, your default account applies.

nom-de-git never edits a file you wrote. It never makes keys, logs you in, or changes what `gh`
stores. The command is `ndg`.

## What it switches

For each folder, all of these follow the account:

- **Commits:** author name, email, and SSH signing.
- **SSH:** the key git offers to github.com.
- **https:** the token git sends to github.com, taken from `gh`.
- **gh:** the account `gh` acts as.

They always switch together.

## The default

A folder gets the account of the nearest listed folder at or above it. If none is listed, it gets
your default account, which you name in the config. For a repo, the search starts where its
`.git` lives, so a worktree keeps its repo's account. Nothing else picks an account: not the
remote, not the repo owner, not a flag you pass to `gh`.

## Before you start

You need git and `gh`. Homebrew has both: `brew install git gh`. The tests use git 2.52 and `gh`
2.83; older versions are not tested.

## Install

```
brew install campfireshuffle/tap/nom-de-git
```

This installs the `ndg` command. To build it from source instead, run `go build ./cmd/ndg` in a
clone of this repo and put the `ndg` it makes on your `PATH`. macOS and Linux are the supported
platforms; the tests run on both and never reach GitHub, so they check what git and `gh` are
handed, not what GitHub does with it. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) lists what is not tested.

## Set up

The example has two accounts: `personal` (GitHub login `alice`, the default) and `work` (login
`bob`, for everything under `~/work`). Use your own labels and logins.

### 1. Log in to gh, once per account

```
gh auth login --scopes admin:public_key,admin:ssh_signing_key
```

Run it once for each account. Check that your browser is signed in to the account you mean each
time. The extra scopes let you add SSH keys with `gh` in step 6. Either protocol works. If `gh`
offers to upload an SSH key, skip it: step 2 makes one per account.

Log in before step 5. If `gh` asks to set up git with your credentials, it writes a block to
`~/.gitconfig`. That block must sit above the include line you add in step 5.

### 2. Make an SSH key per account

```
ssh-keygen -t ed25519 -f ~/.ssh/nom-de-git-personal
ssh-keygen -t ed25519 -f ~/.ssh/nom-de-git-work
```

The name is `~/.ssh/nom-de-git-<label>`. Each account needs its key: commits are always signed.
A passphrase works; add the key to your SSH agent (`ssh-add`) to type it once, not on every commit
and push.

### 3. Write the config

Run `mkdir -p ~/.config/nom-de-git` and create `~/.config/nom-de-git/config.toml`:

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

- The header (`[personal]`, `[work]`) is a label you choose: lower-case letters, digits, `-` and `_`.
- `default` names the account used wherever no listed folder applies.
- `github` is the login you used with `gh auth login`. Two blocks may share a login, for example to
  use a work email under `~/work` with your own GitHub account.
- `name` and `email` go on your commits.
- `folders` entries start with `~/` or `/`. Each covers that folder and everything under it. There
  are no patterns: every character is taken as typed. A symlink means the folder it points to.
- Optional `key`: the path of the account's SSH key, instead of `~/.ssh/nom-de-git-<label>`. Its
  `.pub` file signs commits.
- Optional `ssh_command`: the command git runs for SSH, for example to use an SSH agent. That
  account still signs with `~/.ssh/nom-de-git-<label>.pub`. Set `key` or `ssh_command`, not both.

The order of blocks and keys does not matter. One folder cannot belong to two accounts.

If anything in the config is wrong, `ndg` refuses all of it, changes nothing, and prints one line
such as:

```
ndg: config.toml line 12: unknown key color in [work]
```

### 4. Generate the files

```
ndg apply
```

It writes only inside `~/.config/nom-de-git/` and prints nothing when it works. Run it again every
time you edit the config.

### 5. Add two lines

At the very end of `~/.gitconfig`:

```
[include]
  path = ~/.config/nom-de-git/gitconfig
```

It must be the last thing in the file. A setting after it for the same key silently wins over
your accounts. It must be in `~/.gitconfig`, not `~/.config/git/config`, because `~/.gitconfig`
wins over that file.

At the end of your shell's startup file, below Homebrew's `brew shellenv` line if it is there:
`~/.zshrc` for zsh; for bash, `~/.bash_profile` on a Mac and `~/.bashrc` on Linux.

```
export PATH="$HOME/.config/nom-de-git/bin:$PATH"
```

For fish, put `fish_add_path --path --move ~/.config/nom-de-git/bin` in
`~/.config/fish/config.fish`.

The folder must come first on `PATH`, so that `gh` runs through nom-de-git: put the line below
anything else that adds to the front. On a Mac, `~/.zshenv` is too early: it runs before
Homebrew's line in `~/.zprofile`.

Open a new terminal.

If you used SSH host aliases to switch accounts, change those remotes to plain `git@github.com:...`.
An alias keeps its own key.

### 6. Add each key to GitHub

Go to a folder of the account and add its key there. `gh` acts as that folder's account.

```
mkdir -p ~/work && cd ~/work
gh ssh-key add ~/.ssh/nom-de-git-work.pub --type authentication
gh ssh-key add ~/.ssh/nom-de-git-work.pub --type signing

cd ~
gh ssh-key add ~/.ssh/nom-de-git-personal.pub --type authentication
gh ssh-key add ~/.ssh/nom-de-git-personal.pub --type signing
```

You can also add them on github.com under Settings, SSH and GPG keys: once as an authentication
key and once as a signing key.

### 7. Check

Run `ndg` in a repo under `~/work`, in a repo anywhere else (`git init` an empty one if you have
none), and once outside any repo. Every row after the first should show the same value twice.

## Reading the report

`ndg` prints one table and writes nothing. In a repo under `~/work`:

```
account  work                                                 /home/you/work
name     Bob Example                                          Bob Example
email    bob@acme.example                                     bob@acme.example
signing  /home/you/.ssh/nom-de-git-work.pub                   /home/you/.ssh/nom-de-git-work.pub
ssh      ssh -F /home/you/.config/nom-de-git/work.ssh_config  ssh -F /home/you/.config/nom-de-git/work.ssh_config
gh       bob                                                  bob
```

The first row is the account and the folder that chose it, or `default`. Every other row is one
channel: what your config expects, then what will really be used here. The git rows come from git
itself. The `gh` row is the account nom-de-git hands `gh`. Outside a repo, only `account` and `gh`
show.

On a terminal the columns are padded and the last one is green or red. With `NO_COLOR` set, or
piped, the fields are separated by one TAB. This lists only the rows that differ:

```
ndg | awk -F'\t' 'NR>1 && $2!=$3'
```

Exit codes:

- `0`: every row matches.
- `1`: at least one row differs.
- `2`: the config was refused.

Special values in the last column:

- `name`, `email`: `author / committer` when the two differ.
- `signing`: `off` when commits are not signed; `none` when the key file is missing.
- `gh`: `token` when `GH_TOKEN` or `GITHUB_TOKEN` is set. nom-de-git then leaves `gh` alone and `gh`
  uses that token.
- `gh`: `GH_HOST` when `GH_HOST` is set and not empty. nom-de-git leaves `gh` alone (see Enterprise hosts).
- `gh`: `none` when nom-de-git hands `gh` nothing: the `gh` on your `PATH` is not nom-de-git's, or
  you have not run `ndg apply` yet.

The report gives no reasons. When a row differs, the usual causes are: you edited the config but
did not run `ndg apply`; the include line is missing or not last; the repo sets its own value
(check `git config --local --list`); a variable such as `GIT_SSH_COMMAND` is set in your shell; or
the `PATH` line is missing or not first.

The report never runs `gh` and never talks to GitHub. If an account is not logged in, you find out
when you use it: `ndg: bob is not logged in to gh`.

## Limits

- Nothing checks at commit or push time. Only `ndg` shows a difference.
- The report does not check https.
- A repo reached through a symlink inside a listed folder gets that folder's account for git, but
  `gh` follows the real path. `ndg` there shows rows that differ.
- Move a repo to another folder and its account changes.
- `gh repo clone acme/x` runs as the account of the folder you are in, whoever owns the repo.
  Clone from inside the folder you want.
- Programs that skip the `PATH` line (a full path to `gh`, an app that reads no shell startup
  file) get `gh`'s own active account.
- `GIT_SSH_COMMAND` beats the account's SSH command. Homebrew sets it for its own git runs when
  `HOMEBREW_SSH_CONFIG_PATH` is set; `ndg` cannot see that.
- Keys your own `~/.ssh/config` offers to github.com, or to every host, are offered too, after the
  account's key.
- A remote that uses a host alias from your `~/.ssh/config`, such as `git@github-work:acme/x.git`,
  keeps the alias's key. Change it to `git@github.com:acme/x.git`.
- Gists cloned with git use `gh`'s active account.
- Organisations with SSO need each key authorised on GitHub.
- GitHub.com only. Repos on other hosts get their folder's name, email and signing, but their SSH
  stays as it was.

## Enterprise hosts

nom-de-git manages github.com only.

If you use GitHub Enterprise Server or a `*.ghe.com` host, set `GH_HOST` for that work. Whenever
`GH_HOST` is set to any non-empty value, nom-de-git steps aside: `gh` runs untouched and gets no
token from nom-de-git. The report's `gh` row shows `GH_HOST`.

Set `GH_HOST` in your `*.ghe.com` repos. Without it, `gh` gets the github.com token there. A tool such as direnv can set it per folder.

A cleaner fix needs a change in `gh` itself; it is tracked in
[campfireshuffle/nom-de-git#1](https://github.com/campfireshuffle/nom-de-git/issues/1).

## Uninstall

1. Remove the include line from `~/.gitconfig` and the `PATH` line from your shell's startup file.
2. Run `brew uninstall nom-de-git`.
3. Delete `~/.config/nom-de-git/`.

Do step 1 first. Until those lines are gone, git still switches accounts but `gh` does not.

Your keys in `~/.ssh` and your `gh` logins stay as they are.

## More

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how it works, and the test behind each claim.
- [CONTRIBUTING.md](CONTRIBUTING.md): how to build and test `ndg`, and how changes are proven.
