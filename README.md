# nom-de-git

One GitHub account per folder, for git and `gh`.

<p align="center"><img src="docs/images/ndg.webp" width="800" alt="ndg run in a work repo and in a personal repo: each shows its own account, email, signing key, SSH key and gh login"></p>

List your folders once. In each of them, commits, pushes and `gh` all use that
folder's account, so nothing goes out as the wrong you. There is nothing to
switch, and nom-de-git never edits a file you wrote.

## Install

```sh
brew install campfireshuffle/tap/nom-de-git
```

This installs `ndg`, for macOS and Linux. For `gh` commands and `https://` remotes
you also need [`gh`](https://cli.github.com).

## Quick start

With two accounts, `alice` (the default) and `bob` (for `~/work`):

1. **Log in to `gh`** with each account you haven't already:

   ```sh
   gh auth login
   ```

   Each account also needs its own SSH key. Use the ones you have, or
   [make one](docs/setup.md#keys).

2. **List your accounts** in `~/.config/nom-de-git/config.toml`:

   ```toml
   default = "personal"

   [personal]
   github = "alice"
   name   = "Alice Example"
   email  = "alice@home.example"
   key    = "~/.ssh/id_ed25519"

   [work]
   github  = "bob"
   name    = "Bob Example"
   email   = "bob@acme.example"
   folders = ["~/work"]
   key     = "~/.ssh/id_work"
   ```

   `key` is that account's SSH key. Leave it out if the key is named
   `~/.ssh/nom-de-git-work`, after the account.

3. **Run `ndg apply`**, now and after every edit to that file.

4. **Add two lines.** At the very end of `~/.gitconfig`:

   ```gitconfig
   [include]
     path = ~/.config/nom-de-git/gitconfig
   ```

   At the end of `~/.zshrc` ([bash and fish](docs/setup.md#your-shell)):

   ```sh
   export PATH="$HOME/.config/nom-de-git/bin:$PATH"
   ```

5. **Open a new terminal** and run `ndg` in a repo. Every row should be green.

ndg signs your commits with the same key. For GitHub to show them as Verified,
[add it as a signing key](docs/setup.md#add-a-key-to-github) too.

## Use it

Work as usual. To see who you are in a folder, run `ndg`. Each row shows what
you asked for, then what is in effect; green means they match.

```sh
cd ~/work/api && ndg
```

A red row? See [troubleshooting](docs/troubleshooting.md).

## Learn more

- [Setup in detail](docs/setup.md): keys, shells, moving from SSH aliases, uninstall
- [Examples](docs/examples.md): nested folders, two emails, 1Password, Homebrew taps, Enterprise
- [Config reference](docs/config.md)
- [Troubleshooting and limits](docs/troubleshooting.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Contributing](CONTRIBUTING.md) and [security](SECURITY.md)
