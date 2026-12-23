# Setup in detail

The [quick start](../README.md#quick-start) is all most people need. This page
has the reasons and the variations.

## Logging in to gh

Run `gh auth login` once per account, and check that your browser is signed in
to the account you mean each time. The extra scopes let `gh ssh-key add` upload
your keys. If `gh` offers to upload a key itself, skip it.

Log in before you add the include line. If `gh` asks to set up git with your
credentials, it writes a block to `~/.gitconfig`, and that block must stay above
the include line.

## Keys

Each account needs its own key at `~/.ssh/nom-de-git-<label>`, where the label
is the name in the config's `[brackets]`. The same key signs your commits.

- **You already have a key?** Point to it with [`key`](config.md#an-account).
- **It has a passphrase?** Add it to your SSH agent with `ssh-add`, or you type
  it on every commit and push.
- **It lives in an agent, such as 1Password?** See
  [the example](examples.md#keep-the-key-in-1password-or-another-agent).

You can also add keys on github.com under Settings, SSH and GPG keys: once as an
authentication key and once as a signing key. An organisation with SSO needs
each key authorised there too.

## The include line

It must be the last thing in `~/.gitconfig`: a later setting for the same key
wins. It must be in `~/.gitconfig` itself, because that file beats
`~/.config/git/config`.

## Your shell

The `PATH` line makes `gh` run through nom-de-git, so its folder must come first.
Put the line at the end of the file, below Homebrew's `brew shellenv`:

| Shell | File | Line |
|---|---|---|
| zsh | `~/.zshrc` | `export PATH="$HOME/.config/nom-de-git/bin:$PATH"` |
| bash on a Mac | `~/.bash_profile` | the same |
| bash on Linux | `~/.bashrc` | the same |
| fish | `~/.config/fish/config.fish` | `fish_add_path --path --move ~/.config/nom-de-git/bin` |

`~/.zshenv` is too early on a Mac: Homebrew's line runs after it.

## Moving from SSH host aliases

If your remotes use an alias such as `git@github-work:acme/api.git`, they keep
the alias's key, whatever the folder. Change them back:

```sh
git remote set-url origin git@github.com:acme/api.git
```

The rest of your `~/.ssh/config` keeps working.

## Uninstall

1. Remove the include line and the `PATH` line. Do this first: until they are
   gone, git still switches accounts but `gh` does not.
2. Run `brew uninstall nom-de-git`.
3. Delete `~/.config/nom-de-git/`.

Your keys and your `gh` logins stay as they are.
