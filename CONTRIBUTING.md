# Contributing

nom-de-git decides which GitHub identity git and `gh` use. A mistake means commits, pushes or
comments made as the wrong person, with nothing saying so. So every claim in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) is proven by a test that runs in a throwaway
container, and the design is only allowed to shrink.

## The safety rule

Never run an experiment against your real home folder. Not `ndg apply` with a test config, not
`gh auth`, not `git config --global`, not ssh. Your `~/.gitconfig`, `~/.ssh` and `gh`'s login store
are what this tool protects. Every experiment runs in a container with an empty `HOME`, no network,
and only the folders under test mounted, read-only: `spikes/`, and for the `gh` differential check
also the check's own folder and the wrapper's folder. The macOS cases run in a throwaway macOS
virtual machine instead, each with its own throwaway `HOME`.

## What is here

- `docs/ARCHITECTURE.md`: the design. A tag like `[s03]` names the spike that proves a sentence.
- `cmd/ndg/`, `internal/`: `ndg`, in Go. Reached through a link named `gh`, the same binary is the
  `gh` wrapper.
- `spikes/`: one shell script per claim, each run against the `ndg` binary.
- `spikes/candidates/`: spikes for ideas not yet in the design.
- `spikes/macos/run.sh`: the macOS cases, run by GitHub Actions.
- `checks/gh-differential/`: a generated check of the `gh` wrapper.
- `tools/verify.sh`: cheap lint and the ratchet on the design.

You need Go (the version in `go.mod` or later) and Docker. The image is `nom-de-git-spike` (Alpine
with git, OpenSSH and `gh`), built from `spikes/Dockerfile`:

```
docker build -t nom-de-git-spike spikes
```

## Spikes

Each spike states one claim in its header and checks it with real git, ssh and `gh`:

```sh
# CLAIM: in ~/.gitconfig the last value wins. ...
# MUTANT: the line is put first, before the person's own settings.
. /spikes/lib.sh
...
eq "a value set after the line silently wins" "$(git -C work/q config user.email)" stray@late
done_spike
```

`eq NAME ACTUAL EXPECTED` prints an `ok` or `FAIL` line; `done_spike` exits non-zero after any
`FAIL`. The helpers in `lib.sh` only set a scene, as a person would: write `config.toml`, make a key,
add the include line. Only `ndg apply` writes generated files.

**Mutants.** A test that cannot fail proves nothing. With `MUTANT=1` a spike breaks the thing under
test on purpose and must then fail. A spike whose header says `# MUTANTS: N` has N ways to break it
(`mut 2`). Most ways name a break compiled into `ndg`: `mutant && export NDG_BREAK=runs-gh`. The code
holds it as `if brk.Is("runs-gh") { ... }` (package `internal/brk`). Breaks exist only in a build
with the tag `ndgbreak`; in the shipped build `brk.Is` is a constant false and the compiler drops
them. A few ways break the scene instead: a generated file edited by hand, a step the person skips.

**The two builds.** `spikes/run.sh` first builds `ndg` from the module for Linux on the image's
architecture, with `CGO_ENABLED=0`:

- `spikes/.bin/ndg`: the shipped build, `go build -trimpath ./cmd/ndg`. Every pass run uses it.
- `spikes/.bin/ndg-break`: the same with `-tags ndgbreak`. Every mutant run uses it.

`spikes/.bin/` is ignored by git.

Run them from the repo root:

| Command | What it does |
|---|---|
| `spikes/run.sh` | every numbered spike must pass |
| `spikes/run.sh --mutants` | every numbered spike, broken in each of its ways, must fail |
| `spikes/run.sh --doctor` | both, plus a check that containers have no network, no host home and an empty `HOME` |
| `spikes/run.sh --candidates` | the same two runs for `spikes/candidates/` only |
| `spikes/run.sh s03` | one spike and its mutants, by number, file name or path |

A mutant is "caught" when the spike prints a `FAIL` line and exits non-zero. "SURVIVED" means the
spike passed while broken. "CRASHED" means it exited non-zero with no `FAIL` line. Both count as
failures.

Each spike gets its own container: `--network none`, only `spikes/` mounted, read-only. After a
build, this runs one spike by hand (`MUTANT=1` for its first mutant):

```
docker run --rm --network none -e MUTANT=0 -v "$PWD/spikes:/spikes:ro" nom-de-git-spike sh /spikes/s03-include-line-last.sh
```

`spikes/run.sh` builds the image if it is missing. That build and a first download of the Go
modules are the only steps that use the network.

## The macOS cases

Some claims need a real Mac: letter case on a disk that ignores it, git's `osxkeychain` helper, the
startup files of zsh and bash with Homebrew, `ndg` installed under `/opt/homebrew`.
`spikes/macos/run.sh` checks them. Its header lists the cases (cited as `[mac-a]` and so on) and the
mutant that breaks each.

Never run it on your own Mac: case d writes in `/opt/homebrew`. GitHub Actions runs it on a
throwaway Apple silicon machine (`.github/workflows/macos.yml`): every case must pass, then every
case, broken on purpose, must fail. It runs on each push to `main`. To run it on another branch:

```
gh workflow run macos.yml --ref my-branch
```

The log starts with the macOS, git, gh and shell versions. The cases use no secrets: they write
made-up logins into a throwaway `HOME`, and a layer in front of the real `gh` lets only
`gh auth …` through.

## The gh differential check

**Promise.** Wherever you run `gh`, whatever the command names, it runs as the one account of the
folder you are in. **Harm when it breaks:** a pull request, comment or clone made as the wrong
person.

`checks/gh-differential/run.sh` generates `gh` command lines, runs each through the wrapper, and
compares the account the real `gh` was handed with an answer taken from git.

| Command | What it does |
|---|---|
| `checks/gh-differential/run.sh` | the committed seeds 1 to 4 against `spikes/.bin/ndg` as `gh`: about 6,000 cases, about 95 s |
| `checks/gh-differential/run.sh --wrapper PATH` | the same against another wrapper |
| `checks/gh-differential/run.sh --mutants` | the shipped build must agree with no tag; every mutant must be caught |
| `checks/gh-differential/run.sh --seed N` | one fresh seed instead of the committed ones |
| `checks/gh-differential/run.sh --no-tags`, `--verbose` | ignore `tags.tsv`; print the shortest case each tag excuses |

It needs the image, and builds both binaries as `spikes/run.sh` does. Containers have no network
and mount `spikes/`, the check and the wrapper's folder read-only.

**The rule it checks.**

1. `gh auth …` passes through with no token added.
2. A preset `GH_TOKEN` or `GITHUB_TOKEN` is left alone. So is any non-empty `GH_HOST`, even
   `github.com`: `gh` runs untouched and the value is never read. An empty `GH_HOST` counts as unset.
3. Otherwise `gh` gets the token of the folder's account, found by the path search: start where you
   are (for a repo, where its `.git` lives), go up until a listed folder, else the default.
4. Nothing the command names changes that: not `-R` or `--repo` in any spelling, not `GH_REPO`, not
   a github.com link, not an `owner/name` argument.
5. If that account is logged out, `gh` never runs: non-zero exit, one line on stderr, nothing on
   stdout.
6. The wrapper adds or removes no argument, prints nothing of its own, and changes no file.

**The oracle.** `oracle.awk` never reads a case's arguments. It asks git: `git rev-parse --git-dir`
for "am I in a repo", `git config user.email` for a repo's account (each test account's email is
`LOGIN@example.test`), a throwaway repo made in place for a folder outside any repo, and
`GIT_DIR=/dev/null git config user.email` for the default. Before any case runs, `inside.sh`
compares every git answer with what `world.sh` built and stops with `CHECK BROKEN` on a difference.

**Cases.** Each seed builds one world and about 1,500 cases. `world.sh` writes the `config.toml` a
person would write and runs `ndg apply`. alice is the default; bob lists `~/work`; carol
lists `~/pin/one` and `~/work/side/`, nested inside bob's. The seed picks the block order and
whether the include line is last. 28 places: plain folders, listed folders and folders inside
them, look-alike names (`~/wor`, `~/workx`), a symlink, repos with remotes of every kind,
worktrees, a bare repo. About 49 commands per place: every `-R`/`--repo`/`GH_REPO` spelling, URL
and `owner/name` arguments, `gh auth`, preset tokens, `GH_HOST` in many spellings, logged-out
accounts. For every case it also checks that `gh` got exactly the arguments given, that its
output and exit code pass through, and that `gh`'s store, `~/.gitconfig` and nom-de-git's files
are unchanged.

**Mutants.** Twelve breaks in `internal/wrapper`, listed in `run.sh` and each run as
`spikes/.bin/ndg-break` with `NDG_BREAK` set to its name. Each breaks one rule: honouring `-R`,
`--repo`, `GH_REPO`, a URL or an `owner/name`; skipping the path search outside a repo; a token for
`gh auth`; replacing a preset token; ignoring or reading `GH_HOST`; printing a line; adding an
argument. All must be caught. A new one is a `brk.Is` break plus its name in `run.sh`.

**Load.** At most four containers run at once, eight cases each. More overload a small Docker VM
(2 CPUs, 2 GB): `gh` is killed for memory, and the wrapper then says the account is not logged in.
Each case gets 20 s. A case that times out gets one more try with 120 s. If that times out too, the
case is not judged: the seed prints an `INFRA` line, not a disagreement, and the run fails. A
timeout never counts as catching a mutant. `INFRA` means an overloaded machine or a wrapper that
hangs; rerun on a quiet machine to tell which.

**Tags.** `tags.tsv` can excuse a known failure class. It holds none. A tag that excuses nothing
fails the committed run.

**What a pass does not cover.** The committed seeds and one world shape, not every command line.
17 of the 28 places are the default account's, so a wrapper wrong only for a non-default account
inside a repo has 6 repo places to show it. The real `gh` runs only for `gh auth`, so nothing
checks that GitHub accepts the token. The world comes from `ndg apply`. Not generated:
`-R` inside grouped short flags, `--`, `-R` twice, `http://` links, `GH_ENTERPRISE_TOKEN`, an
inherited `GIT_DIR`, `insteadOf` or `pushurl` remotes, submodules, names with spaces, an empty
config, the wrapper reached through a symlink (s10 covers it), a missing real `gh`. Cases run
eight at a time, so a changed file may be reported on a neighbouring case.

## tools/verify.sh

```
tools/verify.sh               # lint, then print the design's surface counts
tools/verify.sh --against main
```

The lint fails if the design cites a spike that does not exist, or if a spike is not cited. The
counts are the list items under each heading of the design's "Surface" section (commands, files it
writes, edits to your files, things you must remember, parts that run) and its word count.

`--against REV` is the ratchet. It fails if any surface count grew since REV, if the design grew
more than 10% in words, or if there are fewer spikes than in REV. For a REV from before the design
moved to `docs/`, it reads `DESIGN.md`. It needs no Docker.

## Proposing a change

1. **Prefer removing.** Dropping a capability beats adding handling. A bug is a wrong identity in a
   setup a real person would have. Exotic inputs (odd bytes in environment variables, unusual file
   syntax) go in the Limits section, not in code.
2. **Write the spike first**, in `spikes/candidates/`. It must fail against the current `ndg` and
   pass with your change.
3. **Give it a mutant**: one way to undo your change, as an `NDG_BREAK` break, that the spike
   catches. `spikes/run.sh --candidates` shows both.
4. **Land it**: move it to a numbered spike, cite it in `docs/ARCHITECTURE.md`, and run
   `spikes/run.sh --doctor` and `tools/verify.sh --against main`. If you touched the `gh` wrapper,
   also run `checks/gh-differential/run.sh` and `checks/gh-differential/run.sh --mutants`.

Keep commits small, with conventional messages (`fix(gh): ...`, `docs: ...`).

## Building ndg

```
go build ./cmd/ndg            # ./ndg for this machine
```

Before a commit that touches Go:

```
gofmt -l .                    # prints nothing
go vet ./... && go vet -tags ndgbreak ./...
go test ./...
```

The spikes, not `go test`, prove the design. `go test` covers the config parser alone.
