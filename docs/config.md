# Config reference

`~/.config/nom-de-git/config.toml` is the one file you write. Run `ndg apply`
after each edit.

```toml
default = "personal"

[personal]
github = "alice"
name   = "Alice Example"
email  = "alice@home.example"

[work]
github  = "bob"
name    = "Bob Example"
email   = "bob@acme.example"
folders = ["~/work"]
key     = "~/.ssh/id_work"
```

`default` names the account for every folder that isn't listed.

## An account

Each `[label]` is an account. Labels use lower-case letters, digits, `-` and `_`.

| Key | | Meaning |
|---|---|---|
| `github` | required | The login you gave `gh auth login`. Two accounts may share one |
| `name`, `email` | required | What your commits say |
| `folders` | optional | Folders that use this account, with everything under them |
| `key` | optional | The SSH key, instead of `~/.ssh/nom-de-git-<label>`. Its `.pub` signs commits |
| `ssh_command` | optional | The whole command git runs for SSH, instead of `key`. Commits are still signed with `~/.ssh/nom-de-git-<label>.pub` |

## Folders

- An entry starts with `~/` or `/`. There are no patterns.
- The nearest listed folder at or above you wins, so accounts can nest.
- A repo counts where its `.git` lives: a worktree keeps its repo's account.
- A symlink means the folder it points to.
- One folder can't belong to two accounts.

The order of accounts and entries doesn't matter.

## Mistakes

A config with any mistake is refused whole. Nothing changes, and `ndg` says
where to look:

```
ndg: config.toml line 12: unknown key color in [work]
```

## Generated files

`ndg apply` writes only in `~/.config/nom-de-git/`. Edit `config.toml` alone; the
other files are remade from it. To keep it in your dotfiles, sync `config.toml`
and run `ndg apply` on each machine.
