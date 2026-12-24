# Contributing

How nom-de-git works is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). User guides are in
[docs/](docs/).

A mistake here means a commit, push or comment made as the wrong person, with nothing saying so. So
every claim in the architecture is proven by a test with real git, ssh and `gh`, and every test is
itself tested: broken on purpose, it must fail.

## The safety rule

Never try things out against your real home folder: not `ndg apply` with a test config, not
`gh auth`, not `git config --global`. The checks run in containers with an empty `HOME`, no network,
and only the folders under test mounted, read-only. The macOS cases run on a throwaway machine.

## Build and test

You need Go (the version in `go.mod` or later) and Docker.

```sh
make build     # bin/ndg
make test      # gofmt, go vet, go test and the design lint: seconds, no Docker
make verify    # make test, then every spike and the gh differential, with their mutants: minutes
```

Work on one claim at a time with `verification/spikes/run.sh s07`.

## What is where

| Folder | Holds |
|---|---|
| `cmd/ndg/` | The entry point. Run through a link named `gh`, the same binary is the `gh` wrapper |
| `internal/` | The code, one package per job |
| `verification/` | The checks below |
| `docs/` | The architecture and the user guides |

## Checks

| Check | Proves | Run | Broken on purpose |
|---|---|---|---|
| Spikes | Each `[sNN]` claim in the architecture | `verification/spikes/run.sh` | `--mutants` |
| gh differential | `gh` always gets the folder's account | `verification/gh-differential/run.sh` | `--mutants` |
| macOS cases | Each `[mac-x]` claim | GitHub Actions only | in the same run |
| Design lint | Every spike is cited, and the design doesn't grow | `verification/design.sh --against main` | |

### Spikes

A spike is one shell script with one claim:

```sh
# CLAIM: in ~/.gitconfig the last value wins. ...
# MUTANT: the line is put first, before the person's own settings.
. /spikes/lib.sh
...
eq "a value set after the line silently wins" "$(git -C work/q config user.email)" stray@late
done_spike
```

`eq NAME ACTUAL EXPECTED` prints `ok` or `FAIL`. `lib.sh` sets the scene as a person would; only
`ndg apply` writes generated files.

| Command | Does |
|---|---|
| `verification/spikes/run.sh` | Every spike must pass |
| `verification/spikes/run.sh --mutants` | Every spike, broken in each of its ways, must fail |
| `verification/spikes/run.sh --doctor` | Both, plus a check that the containers are isolated |
| `verification/spikes/run.sh s03` | One spike and its mutants |

**Mutants.** With `MUTANT=1` a spike breaks the thing it tests and must print a `FAIL` line. Most
name a break in the Go code, `if mutant.Is("runs-gh") { … }`, which exists only in a build with the tag
`ndgbreak`. `run.sh` builds both: pass runs use the shipped build, mutant runs the tagged one.
`# MUTANTS: 3` in the header means three ways. "SURVIVED" and "CRASHED" both count as failures.

One container runs per Docker CPU. Give Docker more CPUs and memory to go faster, or set `JOBS`.

### gh differential

It generates about 6,000 `gh` commands in 28 folders and repos, runs each through the wrapper, and
compares the account the real `gh` was handed with an answer taken from git, never from the command.
The rule:

1. `gh auth …`, a preset `GH_TOKEN` or `GITHUB_TOKEN`, or any non-empty `GH_HOST`: `gh` runs untouched.
2. Otherwise `gh` gets the token of the folder's account, whatever the command names: not `-R`, not
   `GH_REPO`, not a link, not an `owner/name`.
3. If that account is logged out, `gh` never runs.
4. The wrapper adds no argument, prints nothing and changes no file.

`--seed N` tries a fresh seed; `--wrapper PATH` checks another binary. An `INFRA` line means a case
timed out twice: the machine is overloaded or the wrapper hangs. It fails the run and never counts as
catching a mutant.

It doesn't cover every command line: `-R` inside grouped short flags or given twice, `http://` links,
`GH_ENTERPRISE_TOKEN`, an inherited `GIT_DIR`, submodules, names with spaces, an empty config. 17 of
the 28 places belong to the default account. The real `gh` runs only for `gh auth`, so nothing checks
that GitHub accepts a token.

### macOS cases

`verification/macos/run.sh` checks what needs a real Mac: letter case, the keychain helper, shell
startup files, Homebrew's layout. Never run it on your own Mac: it writes in `/opt/homebrew`. GitHub
Actions runs it on every pull request, with made-up logins and no secrets.

## Proposing a change

1. **Prefer removing.** A bug is a wrong identity in a setup a real person would have. Unusual inputs
   go under [Limits](docs/ARCHITECTURE.md#limits), not in code.
2. **Write the spike first.** It fails before your change and passes after.
3. **Give it a mutant** that undoes your change.
4. **Cite it** in `docs/ARCHITECTURE.md`, and run `make verify`.

Use small commits with conventional messages, such as `fix(gh): …`. `main` takes pull requests only,
and `make verify` must pass there.

## Releasing

From a clean checkout of `main`:

```sh
make release VERSION=v1.2.3
```

It refuses unless the Linux checks and the macOS cases have both passed on that commit. Pull requests
don't wait for the macOS cases, because GitHub can take hours to find a free Mac. If they are stuck, rerun
them with `gh workflow run macos.yml`.

GoReleaser publishes the GitHub release and opens a pull request on
[campfireshuffle/homebrew-tap](https://github.com/campfireshuffle/homebrew-tap). Merge it, then
`brew upgrade nom-de-git`. A published release and its tag can't be changed, so fix a bad one with
the next version.
