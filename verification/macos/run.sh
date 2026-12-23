#!/bin/sh
# The macOS proofs. They need a real Mac, so they cannot run in the Linux container: GitHub Actions runs
# them on a throwaway macOS machine (.github/workflows/macos.yml). Never run them on your own Mac: case d
# writes in /opt/homebrew.
#
#   verification/macos/run.sh --pack DIR    build ndg for darwin/arm64 (the shipped build and the ndgbreak build)
#                                           and copy both with this script to DIR
#   DIR/run.sh                             every case must pass
#   DIR/run.sh --mutants                   every case, broken on purpose, must fail
#
# The machine needs Apple's git and Homebrew at /opt/homebrew with git and gh. Each case runs with a
# throwaway HOME under /Users/Shared; nothing logs in to GitHub: gh's logins are made-up tokens in its own
# hosts.yml, and a layer in front of the real gh records the token it is handed and runs only `gh auth ...`.
#
# CASES (and the mutant that breaks each)
#   a  letter case: after `cd ~/WORK/sub` (the folder is work), gh and ndg give the work account. [trusts-PWD]
#   a2 a folder listed as ~/Work (the folder is work) is the work account, for git, gh and ndg. [typed-case]
#   b  Apple's git and Homebrew's git both have `credential.helper osxkeychain` in their own config; in a
#      folder of an account, `git credential fill` returns that account's token and never runs the
#      keychain helper. [the include line is missing]
#   c  zsh, a login shell from a clean environment, interactive or running one command: with Homebrew's
#      `brew shellenv` line and then the PATH line at the end of ~/.zprofile, `gh` is the wrapper.
#      [the PATH line in ~/.zshenv, or in ~/.zshrc]
#   c2 bash, a login shell from a clean environment, as Terminal starts it: with Homebrew's
#      `brew shellenv` line and then the PATH line at the end of ~/.bash_profile, as README.md says,
#      `gh` is the wrapper. [the PATH line in ~/.bashrc, which ~/.bash_profile runs at its top]
#   d  with ndg installed as Homebrew does (/opt/homebrew/bin/ndg, a link into the Cellar), `ndg apply`
#      links bin/gh to /opt/homebrew/bin/ndg, and gh still works after an upgrade moves the Cellar
#      folder. [self-resolved]
#   e  ndg's report: every row right in a work repo, outside a repo, and in a default folder.
#      [report-asks-git: the gh row asks git, which outside a repo cannot see the folder]
set -u
here=$(cd "$(dirname "$0")" && pwd -P)

if [ "${1:-}" = --pack ]; then
  [ $# -eq 2 ] || { echo "usage: run.sh --pack DIR" >&2; exit 2; }
  mkdir -p "$2/.bin" || exit 2
  (cd "$here/../.." && export CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 &&
    go build -trimpath -o "$2/.bin/ndg" ./cmd/ndg &&
    go build -tags ndgbreak -trimpath -o "$2/.bin/ndg-break" ./cmd/ndg) || exit 2
  cp "$here/run.sh" "$2/run.sh" || exit 2
  exit 0
fi

mode=${1:-pass}
case $mode in pass|--mutants) ;; *) echo "run.sh: unknown argument $mode" >&2; exit 2 ;; esac
[ $# -le 1 ] || { echo "run.sh: one argument at most" >&2; exit 2; }
[ "$(uname -s)" = Darwin ] || { echo "run.sh: needs a throwaway macOS machine (see the top of this file)" >&2; exit 2; }
for t in /usr/bin/git /opt/homebrew/bin/git /opt/homebrew/bin/gh /opt/homebrew/bin/brew; do
  [ -x $t ] || { echo "run.sh: needs $t" >&2; exit 2; }
done
/usr/bin/xcrun --find git >/dev/null 2>&1 || { echo "run.sh: needs Apple's git (xcode-select --install)" >&2; exit 2; }
[ ! -e /opt/homebrew/bin/ndg ] || { echo "run.sh: /opt/homebrew/bin/ndg exists; use a machine without nom-de-git" >&2; exit 2; }

TAB=$(printf '\t')
BASE=/opt/homebrew/bin:/opt/homebrew/sbin:/usr/bin:/bin:/usr/sbin:/sbin
RC=0
FAILS=0
eq() { # name actual expected
  if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1: got '$2', want '$3'"; FAILS=$((FAILS+1)); fi
}
within() { perl -e 'alarm shift; exec @ARGV' "$@"; } # within SECONDS CMD...

# scene: a throwaway HOME with two accounts logged in to gh (made-up tokens), keys, the config, `ndg apply`,
# and the include line. personal (alice) is the default; work (bob) lists FOLDER.
scene() {
  H=$(mktemp -d /Users/Shared/ndg-mac.XXXXXX) && H=$(cd "$H" && pwd -P)
  export HOME=$H
  G=$H/.config/nom-de-git
  mkdir -p "$G" "$H/.config/gh" "$H/.ssh" "$H/real" "$H/work/sub" "$H/plain"
  cat > "$H/.config/gh/hosts.yml" <<X
github.com:
    git_protocol: https
    users:
        alice:
            oauth_token: tokA
        bob:
            oauth_token: tokB
    user: alice
    oauth_token: tokA
X
  for l in personal work; do ssh-keygen -q -t ed25519 -N '' -C $l -f "$H/.ssh/nom-de-git-$l"; done
  cat > "$G/config.toml" <<X
default = "personal"

[personal]
github = "alice"
name   = "Alice Example"
email  = "alice@example.test"

[work]
github  = "bob"
name    = "Bob Example"
email   = "bob@example.test"
folders = ["$1"]
X
  # the real gh, with a layer in front that records the token it was handed; only `gh auth` reaches it
  printf '#!/bin/sh\necho "$*|GH_TOKEN=${GH_TOKEN-unset}" >> "$HOME/gh.log"\n[ "$1" = auth ] || exit 0\nexec /opt/homebrew/bin/gh "$@"\n' > "$H/real/gh"
  chmod +x "$H/real/gh"
  export PATH="$H/real:$BASE"
  ndg apply || echo "  FAIL ndg apply exit $?"
  printf '[include]\n  path = ~/.config/nom-de-git/gitconfig\n' > "$H/.gitconfig"
  export PATH="$G/bin:$PATH"
}
unscene() { cd /; rm -rf "$H"; }
# gh_in DIR: the token the real gh was handed for `gh repo list` typed in DIR, as the shell's cd spells it
gh_in() { (cd "$1" && within 20 gh repo list >/dev/null 2>&1); tail -1 "$HOME/gh.log" | sed 's/.*GH_TOKEN=//'; }
rep() { (cd "$1" && NO_COLOR=1 ndg 2>&1; echo "exit $?") | tr '\n' '|'; }

run_cases() { # MUT: the mutant to run, or 0 for none
  NDG=$here/.bin/ndg; [ "$MUT" = 0 ] || NDG=$here/.bin/ndg-break
  ndg() { case $NDG in */*) "$NDG" "$@" ;; *) command "$NDG" "$@" ;; esac; }
  unset NDG_BREAK XDG_CONFIG_HOME GH_CONFIG_DIR GH_TOKEN GITHUB_TOKEN GH_HOST GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_SSH_COMMAND GIT_DIR
  only() { [ "$MUT" = 0 ] || case " $* " in *" $MUT "*) ;; *) false ;; esac; }

  if only trusts-PWD; then
    echo "a: cd ~/WORK/sub, the folder is work"
    scene "~/work"; [ "$MUT" = 0 ] || export NDG_BREAK=$MUT
    eq "gh gets the work token"          "$(gh_in "$H/WORK/sub")" tokB
    eq "ndg names the work account"      "$(rep "$H/WORK/sub")" "account${TAB}work${TAB}$H/work|gh${TAB}bob${TAB}bob|exit 0|"
    eq "in plain, still the default"     "$(gh_in "$H/PLAIN")" tokA
    unset NDG_BREAK; unscene
  fi

  if only report-asks-git; then
    echo "e: the report"
    scene "~/work"; [ "$MUT" = 0 ] || export NDG_BREAK=$MUT
    git init -q "$H/work/r"; git init -q "$H/plain/r"
    eq "a work repo: every row right" "$(rep "$H/work/r")" "account${TAB}work${TAB}$H/work|name${TAB}Bob Example${TAB}Bob Example|email${TAB}bob@example.test${TAB}bob@example.test|signing${TAB}$H/.ssh/nom-de-git-work.pub${TAB}$H/.ssh/nom-de-git-work.pub|ssh${TAB}ssh -F $G/work.ssh_config${TAB}ssh -F $G/work.ssh_config|https${TAB}ndg${TAB}ndg|gh${TAB}bob${TAB}bob|exit 0|"
    eq "the same repo entered as ~/WORK/r" "$(rep "$H/WORK/r")" "$(rep "$H/work/r")"
    eq "outside a repo, as ~/WORK/sub" "$(rep "$H/WORK/sub")" "account${TAB}work${TAB}$H/work|gh${TAB}bob${TAB}bob|exit 0|"
    eq "a default repo: every row right" "$(rep "$H/plain/r")" "account${TAB}personal${TAB}default|name${TAB}Alice Example${TAB}Alice Example|email${TAB}alice@example.test${TAB}alice@example.test|signing${TAB}$H/.ssh/nom-de-git-personal.pub${TAB}$H/.ssh/nom-de-git-personal.pub|ssh${TAB}ssh -F $G/personal.ssh_config${TAB}ssh -F $G/personal.ssh_config|https${TAB}ndg${TAB}ndg|gh${TAB}alice${TAB}alice|exit 0|"
    eq "a default folder, outside a repo" "$(rep "$H/plain")" "account${TAB}personal${TAB}default|gh${TAB}alice${TAB}alice|exit 0|"
    unset NDG_BREAK; unscene
  fi

  if only typed-case; then
    echo "a2: listed as ~/Work, the folder is work"
    scene "~/Work"
    [ "$MUT" = 0 ] || { export NDG_BREAK=$MUT; ndg apply; }
    eq "places records the folder as on disk" "$(grep -c "^$H/work$TAB" "$G/places")" 1
    git init -q "$H/work/r"
    eq "git gives the work email"     "$(git -C "$H/work/r" config user.email)" bob@example.test
    eq "gh gets the work token"       "$(gh_in "$H/work/sub")" tokB
    eq "ndg names the work account"   "$(rep "$H/work/sub")" "account${TAB}work${TAB}$H/work|gh${TAB}bob${TAB}bob|exit 0|"
    unset NDG_BREAK; unscene
  fi

  if only no-include; then
    echo "b: git's own osxkeychain helper"
    scene "~/work"
    [ "$MUT" = 0 ] || : > "$H/.gitconfig"
    git init -q "$H/work/r"
    for git in /usr/bin/git /opt/homebrew/bin/git; do
      eq "$git has osxkeychain in its own config" "$(HOME=/var/empty "$git" config --get-all credential.helper | grep -c osxkeychain)" 1
      for d in work/r plain; do
        want=tokB; [ $d = plain ] && want=tokA
        out=$(cd "$H/$d" && printf 'protocol=https\nhost=github.com\n\n' |
          GIT_TRACE="$H/trace" GIT_TERMINAL_PROMPT=0 within 20 "$git" credential fill 2>/dev/null | grep '^password=')
        eq "$git in $d: the account's token" "$out" "password=$want"
        eq "$git in $d: the keychain helper never runs" "$(grep -c 'credential-osxkeychain' "$H/trace")" 0
        rm -f "$H/trace"
      done
      eq "$git with Homebrew's PATH, which has no gh: the account's token" "$(cd "$H/work/r" && printf 'protocol=https\nhost=github.com\n\n' |
        env -i HOME="$H" GIT_TERMINAL_PROMPT=0 PATH=/usr/bin:/bin:/usr/sbin:/sbin "$git" credential fill 2>/dev/null | grep '^password=')" "password=tokB"
    done
    unscene
  fi

  if only zshenv zshrc; then
    echo "c: zsh, brew shellenv and then the PATH line at the end of ~/.zprofile"
    scene "~/work"
    echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' > "$H/.zprofile"
    line='export PATH="$HOME/.config/nom-de-git/bin:$PATH"'
    case $MUT in 0) echo "$line" >> "$H/.zprofile" ;; *) echo "$line" > "$H/.$MUT" ;; esac
    login=$(cd "$H" && within 20 env -i HOME="$H" USER="$(id -un)" LOGNAME="$(id -un)" SHELL=/bin/zsh TERM=xterm-256color \
      PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/zsh -l -i -c 'whence -p gh; print -r -- $PATH' 2>/dev/null)
    eq "a login shell: gh is the wrapper" "$(echo "$login" | head -1)" "$G/bin/gh"
    eq "zsh -lc, as tools run one command: gh is the wrapper" "$(cd "$H" && within 20 env -i HOME="$H" \
      PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/zsh -lc 'whence -p gh' 2>/dev/null)" "$G/bin/gh"
    sub=$(cd "$H" && within 20 env -i HOME="$H" TERM=xterm-256color PATH="$(echo "$login" | tail -1)" /bin/zsh -i -c 'whence -p gh' 2>/dev/null)
    eq "a shell started from it: gh is the wrapper" "$sub" "$G/bin/gh"
    unscene
  fi

  if only bashrc; then
    echo "c2: bash, brew shellenv and then the PATH line at the end of ~/.bash_profile"
    scene "~/work"
    brew='eval "$(/opt/homebrew/bin/brew shellenv)"'
    line='export PATH="$HOME/.config/nom-de-git/bin:$PATH"'
    if [ "$MUT" = 0 ]; then printf '%s\n' "$brew" "$line" > "$H/.bash_profile"
    else printf '%s\n' '[ -r ~/.bashrc ] && . ~/.bashrc' "$brew" > "$H/.bash_profile"; echo "$line" > "$H/.bashrc"; fi
    login=$(cd "$H" && within 20 env -i HOME="$H" USER="$(id -un)" LOGNAME="$(id -un)" SHELL=/bin/bash TERM=xterm-256color \
      PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/bash -l -i -c 'type -P gh; printf "%s\n" "$PATH"' 2>/dev/null)
    eq "a login shell: gh is the wrapper" "$(echo "$login" | head -1)" "$G/bin/gh"
    sub=$(cd "$H" && within 20 env -i HOME="$H" TERM=xterm-256color PATH="$(echo "$login" | tail -1)" /bin/bash -i -c 'type -P gh' 2>/dev/null)
    eq "a shell started from it: gh is the wrapper" "$sub" "$G/bin/gh"
    unscene
  fi

  if only self-resolved; then
    echo "d: ndg installed as Homebrew does"
    C=/opt/homebrew/Cellar/ndg-macos-test
    mkdir -p "$C/1/bin" && cp "$NDG" "$C/1/bin/ndg" && ln -s ../Cellar/ndg-macos-test/1/bin/ndg /opt/homebrew/bin/ndg
    NDG=ndg # as typed, found on PATH
    scene "~/work"
    if [ "$MUT" != 0 ]; then NDG_BREAK=$MUT ndg apply; fi
    eq "bin/gh links to /opt/homebrew/bin/ndg" "$(readlink "$G/bin/gh")" /opt/homebrew/bin/ndg
    eq "gh works through it"          "$(gh_in "$H/work/sub")" tokB
    mv "$C/1" "$C/2"; ln -sf ../Cellar/ndg-macos-test/2/bin/ndg /opt/homebrew/bin/ndg  # an upgrade
    eq "and after an upgrade"         "$(gh_in "$H/work")/$(gh_in "$H/plain")" tokB/tokA
    eq "ndg's gh row after an upgrade" "$(rep "$H/work")" "account${TAB}work${TAB}$H/work|gh${TAB}bob${TAB}bob|exit 0|"
    unscene
    rm -f /opt/homebrew/bin/ndg; rm -rf "$C"
  fi
}

if [ "$mode" = pass ]; then
  echo "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m)"
  echo "$(/usr/bin/git --version) (Apple), $(/opt/homebrew/bin/git --version) (Homebrew), $(/opt/homebrew/bin/gh --version | head -1), $(/bin/zsh --version), bash $(/bin/bash -c 'echo $BASH_VERSION'), $(/opt/homebrew/bin/brew --version | head -1)"
  MUT=0; run_cases; [ $FAILS -eq 0 ] && echo PASS || { echo "FAIL ($FAILS)"; RC=1; }
else
  for MUT in trusts-PWD typed-case no-include zshenv zshrc report-asks-git bashrc self-resolved; do
    out=$(run_cases 2>&1)
    if printf '%s\n' "$out" | grep -q '^  FAIL '; then echo "mutant caught $MUT"; printf '%s\n' "$out" | grep '^  FAIL ' 
    else echo "MUTANT SURVIVED $MUT"; printf '%s\n' "$out"; RC=1; fi
  done
fi
exit $RC
