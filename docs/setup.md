# Setup in detail

The [quick start](../README.md#quick-start) is all most people need. This page
has the reasons and the variations.

## Logging in to gh

`gh` keeps each account's token, and ndg asks it for the right one. You need this for
`gh` commands and `https://` remotes. If you only push over SSH and don't use `gh`, skip
this section and the `PATH` line; the report's `gh` row then says `none`.

Run `gh auth login` once per account, and check that your browser is
signed in to the account you mean each time.

If `gh` asks to be git's credential helper, either answer is fine. Its lines go in
`~/.gitconfig` and must stay above the include line.

## Keys

Each account needs its own SSH key: GitHub takes a key for one account only. The
same key signs your commits, so every account needs one, even if you only use
`https://` remotes.

- **You have one:** point to it with [`key`](config.md#an-account).
- **You don't:** make one, named after the account's label in the config, and leave
  `key` out:

  ```sh
  ssh-keygen -t ed25519 -f ~/.ssh/nom-de-git-work
  ```

- **It has a passphrase:** add it to your SSH agent with `ssh-add`, or you type it on
  every commit and push.
- **It lives in an agent, such as 1Password:** see
  [the example](examples.md#keep-the-key-in-1password-or-another-agent).

## Add a key to GitHub

Signed in as the key's account, open
[github.com/settings/keys](https://github.com/settings/keys) and add the `.pub` file
twice: as an authentication key, for pushes, and as a signing key, for the Verified
badge. An organisation with SSO needs the key authorised there too.

## The include line

At the very end of `~/.gitconfig`:

```gitconfig
[include]
  path = ~/.config/nom-de-git/gitconfig
```

It must be the last thing in `~/.gitconfig`: a later setting for the same key
wins. Tools add settings at the end too, `gh` among them, so `ndg` tells you
when to move it back down. It must be in `~/.gitconfig` itself, because that file beats
`~/.config/git/config`.

## Your shell

The `PATH` line makes `gh` run through nom-de-git, so its folder must come first.
Put the line at the end of the file, below Homebrew's `brew shellenv`:

| Shell | File | Line |
|---|---|---|
| zsh on a Mac | `~/.zprofile` | `export PATH="$HOME/.config/nom-de-git/bin:$PATH"` |
| zsh on Linux | `~/.zshrc` | the same |
| bash on a Mac | `~/.bash_profile` | the same |
| bash on Linux | `~/.bashrc` | the same |
| fish | `~/.config/fish/config.fish` | `fish_add_path --path --move ~/.config/nom-de-git/bin` |

On a Mac, `~/.zshrc` isn't enough: editors and coding agents often run a command with
`zsh -lc`, which skips it. If your `~/.zshrc` changes `PATH` too, add the line at its
end as well. To check:

```sh
zsh -lc 'command -v gh'     # ends in nom-de-git/bin/gh
```

## Moving from SSH host aliases

If your remotes use an alias such as `git@github-work:acme/api.git`, they keep
the alias's key, whatever the folder. Change them back:

```sh
git remote set-url origin git@github.com:acme/api.git
```

The rest of your `~/.ssh/config` keeps working.

## Uninstall

1. Remove the include line and the `PATH` line. Do this first: until they are
   gone, git still switches accounts, but `gh` and `https://` logins don't.
2. Run `brew uninstall nom-de-git`.
3. Delete `~/.config/nom-de-git/`.

Your keys and your `gh` logins stay as they are.
