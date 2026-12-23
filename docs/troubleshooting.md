# Troubleshooting and limits

## Reading the report

Run `ndg` in the folder. When something differs, it shows a table and how to fix
it. This page has the longer version. The first row is the account and the folder that chose
it. Every other row is what you asked for, then what is in effect here. Outside a
repo you see only `account` and `gh`.

```
account  work                                                 /home/you/work
name     Bob Example                                          Bob Example
email    bob@acme.example                                     old@personal.example
signing  /home/you/.ssh/nom-de-git-work.pub                   /home/you/.ssh/nom-de-git-work.pub
ssh      ssh -F /home/you/.config/nom-de-git/work.ssh_config  ssh -F /home/you/.config/nom-de-git/work.ssh_config
https    ndg                                                  ndg
gh       bob                                                  bob
```

Here the repo has its own `user.email`.

| What differs | Usual cause | Fix |
|---|---|---|
| Everything but `gh` | The include line is missing or not last | [The include line](setup.md#the-include-line) |
| One row, in one repo | The repo sets its own value | `git config --local --list`, then `git config --unset KEY` |
| Rows you just edited | The files are out of date | `ndg apply` |
| `signing` says `none` | The key's `.pub` is missing | [Keys](setup.md#keys) |
| `signing` says `off` | The repo or shell turns signing off | `git config commit.gpgsign` |
| `ssh` shows another command | `GIT_SSH_COMMAND` is set | Unset it |
| `https` says `other` | Something was added to `~/.gitconfig` below the include line, often by `gh` | Move the include line back to the end |
| `gh` says `none` | `gh` doesn't run through nom-de-git | [Your shell](setup.md#your-shell), then a new terminal |
| `gh` says `token` | `GH_TOKEN` or `GITHUB_TOKEN` is set, and `gh` uses it | Unset it |
| `gh` says `GH_HOST` | `GH_HOST` is set, so nom-de-git steps aside | Unset it, unless it's for [Enterprise](examples.md#github-enterprise) |
| The wrong account in row one | The folder isn't listed, or a nearer one is | [Folders](config.md#folders) |

## Messages

**`ndg: gh has no token for bob; see gh auth status`**: the account is logged
out, `gh` isn't installed, or it couldn't renew the login, for example offline. Run
`gh auth status`, then `gh auth login` as that account if needed. The report can't
show this, because it never runs `gh`.

**`ndg: cannot find the real gh on PATH`**: install `gh`.

**`Repository not found` on a repo you can see in the browser**: the folder's
account can't read it. Check row one of `ndg`, and that the remote is
`git@github.com:…` and not an [SSH alias](setup.md#moving-from-ssh-host-aliases).

## Limits

- Only `ndg` shows a problem. Nothing checks when you commit or push.
- The `https` row says whose helper git asks, not which account it answers for.
- The folder you are in decides, not the repo you name: `gh repo clone acme/api`
  in `~` runs as your default account.
- If you move a repo, its account changes with its folder.
- Programs that don't read your shell's startup file, or call `gh` by its full
  path, get `gh`'s own active account.
- `GIT_SSH_COMMAND` beats the account's key. Homebrew sets it for its own git when
  `HOMEBREW_SSH_CONFIG_PATH` is set, and `ndg` can't see that.
- Keys your `~/.ssh/config` offers to github.com are still offered, after the
  account's key.
- In a repo reached through a symlink inside a listed folder, git and `gh` can
  disagree. `ndg` shows it.
- `gh` tokens now expire after about 8 hours. `gh` renews them for you, but a single `gh`
  command that runs longer than its token can fail.
- Gists cloned with git use `gh`'s active account.
- Repos on other hosts, such as GitLab, get the folder's name, email and signing.
  Their SSH stays as you set it.
