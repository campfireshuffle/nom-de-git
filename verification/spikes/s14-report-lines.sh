# CLAIM: `ndg` prints one table and nothing else. Line 1: account, the label, the folder the search
# stopped at. Then, in a repo, one line each for name, email, signing, ssh, https and gh: the key, what
# the account's block gives (expected), and what will REALLY be used here (actual), however it came about.
# Piped, every line is exactly three TAB-separated fields with no colour codes, and stderr is empty.
# Exit 0 when every actual equals its expected, 1 when one differs. Under each override the right actual
# differs and no other does; `awk -F'\t' 'NR>1 && $2!=$3'` lists exactly the differing channels.
#   name, email  what git would put on a commit now; author and committer both when they differ
#   signing      the key file git would sign with; off when signing is off; none when the file is missing
#   ssh          the command git would run (GIT_SSH_COMMAND shows; GIT_SSH does not, git ignores it here).
#                GIT_SSH_COMMAND beats the account's core.sshCommand: git runs it, as it does when a program
#                such as Homebrew sets `ssh -F<path>` for its own git runs
#   (GIT_CONFIG in the shell changes no row: `git config` alone reads it, git itself does not)
#   gh           the account nom-de-git hands gh here: the wrapper's own search over the generated list, so it
#                does not depend on the include line. The report runs no gh: a logged-out account still shows
#                here, and the wrapper says so when gh is used. `token` when GH_TOKEN or GITHUB_TOKEN is set;
#                `GH_HOST` when GH_HOST is set to anything (the wrapper then steps aside; the value is never
#                read), on every path; an empty GH_HOST is as unset. none when gh is not the wrapper, or before
#                the first apply: nom-de-git hands gh nothing there
# What a terminal shows is in s24.
#   https        whose credential helper git asks first for github.com: ndg, other, or none; no gh when
#                other programs could not reach gh through it. It names no
#                account: what a helper answers is not predicted
# MUTANTS: 9
#   1 name and email are read from `git config` alone   2 the ssh line ignores GIT_SSH_COMMAND
#   3 the gh line ignores a preset token   4 the signing line ignores whether signing is on
#   5 the gh line assumes gh is the wrapper   6 the report reads GIT_CONFIG, which git itself ignores
#   7 the gh line ignores GH_HOST   8 the gh line reads GH_HOST's value: github.com counts as unset
#   9 the https line assumes the helper is nom-de-git's
. /spikes/lib.sh
NAME='Alice Example' account personal alice@home.example alice; NAME='Bob Example' account work bob@acme.example bob
gh_two_accounts
layout personal 'folder:work:~/work'
PATH=$G/bin:$PATH
mkdir -p work; git init -q work/r; cd work/r
mut 1 && export NDG_BREAK=ident-from-config
mut 2 && export NDG_BREAK=ignores-GIT_SSH_COMMAND
mut 3 && export NDG_BREAK=report-ignores-token
mut 4 && export NDG_BREAK=signing-always
mut 5 && export NDG_BREAK=report-assumes-wrapper
mut 6 && export NDG_BREAK=reads-GIT_CONFIG
mut 7 && export NDG_BREAK=report-ignores-GH_HOST
mut 8 && export NDG_BREAK=report-reads-GH_HOST
mut 9 && export NDG_BREAK=assumes-https
rep() { $NDG 2>/root/err; }
differ() { rep | awk -F'\t' 'NR>1 && $2!=$3 { printf "%s ", $1 }'; }
act() { rep | awk -F'\t' -v k="$1" '$1 == k { print $3 }'; }
# check NAME DIFFERING-KEYS: the channels that differ, exit code, line count, stderr, and the shape of every line
check() { o=$(rep); rc=$?
  eq "$1" "$(printf '%s\n' "$o" | awk -F'\t' 'NR>1 && $2!=$3 { printf "%s ", $1 }')/exit $rc/$(printf '%s\n' "$o" | cut -f1 | tr '\n' ' ')/stderr $(wc -c < /root/err | tr -d ' ')/$(printf '%s\n' "$o" | grep -c -v -E "^[a-z]+${TAB}[^${TAB}]+${TAB}[^${TAB}]+\$")" \
     "$2/exit $([ -z "$2" ] && echo 0 || echo 1)/account name email signing ssh https gh /stderr 0/0"; }
W="ssh -F /root/.config/nom-de-git/work.ssh_config"; K=/root/.ssh/nom-de-git-work.pub
eq "a clean repo, the whole table" "$(rep)" "account${TAB}work${TAB}/root/work
name${TAB}Bob Example${TAB}Bob Example
email${TAB}bob@acme.example${TAB}bob@acme.example
signing${TAB}$K${TAB}$K
ssh${TAB}$W${TAB}$W
https${TAB}ndg${TAB}ndg
gh${TAB}bob${TAB}bob"
check "a clean repo: nothing differs, exit 0, seven lines, nothing on stderr" ""
eq "no colour codes when piped, nor with NO_COLOR set" "$(rep | grep -c "$(printf '\033')")/$(NO_COLOR=1 $NDG | grep -c "$(printf '\033')")" 0/0
cp /root/.gitconfig /root/gc.keep; /usr/bin/gh auth setup-git   # gh makes itself git's helper, below the line
check "gh's own credential block after the line" "https "; eq "its actual, and git does hand out gh's active account" "$(act https)/$(https_as . | sed 's/username=\([a-z]*\).*/\1/')" "other/alice"
cp /root/gc.keep /root/.gitconfig; printf '[credential]\n\thelper = store\n' >> /root/.gitconfig
check "a helper after the line that clears nothing: ndg's is still asked first" ""
cp /root/gc.keep /root/.gitconfig; git config --global core.editor vi; check "a harmless setting after the line" ""
cp /root/gc.keep /root/.gitconfig
git config user.email old@personal.example
check "a user.email set in the repo" "email "; eq "its actual" "$(act email)" old@personal.example
git config --unset user.email
export GIT_AUTHOR_EMAIL=env@x;    check "GIT_AUTHOR_EMAIL in the shell" "email ";  eq "its actual: author and committer" "$(act email)" "env@x / bob@acme.example"; unset GIT_AUTHOR_EMAIL
export GIT_COMMITTER_NAME=Bot;    check "GIT_COMMITTER_NAME in the shell" "name "; eq "its actual" "$(act name)" "Bob Example / Bot"; unset GIT_COMMITTER_NAME
sed -i '1i [author]\n  email = old-author@global' /root/.gitconfig
check "an author.email earlier in ~/.gitconfig" "email "; eq "its actual" "$(act email)" "old-author@global / bob@acme.example"
sed -i '1,2d' /root/.gitconfig
git config commit.gpgsign false; check "signing switched off in the repo" "signing "; eq "its actual" "$(act signing)" off; git config --unset commit.gpgsign
mv $K /root/k.pub; check "the key file is missing" "signing "; eq "its actual" "$(act signing)" none; mv /root/k.pub $K
export GIT_SSH_COMMAND='ssh -F/tmp/brew_ssh_config'; check "GIT_SSH_COMMAND in the shell" "ssh "; eq "its actual" "$(act ssh)" "ssh -F/tmp/brew_ssh_config"
git fetch -q git@github.com:acme/x.git 2>/dev/null
eq "and git runs that one, not the account's core.sshCommand it has" "$(git config core.sshCommand)|$(ssh_line | cut -d' ' -f1)" "$W|-F/tmp/brew_ssh_config"; unset GIT_SSH_COMMAND
git config core.sshCommand 'ssh -i /y'; check "a core.sshCommand set in the repo" "ssh "; eq "its actual" "$(act ssh)" "ssh -i /y"; git config --unset core.sshCommand
printf '[core]\n\tsshCommand = ssh -i /elsewhere\n' > /root/gc2; export GIT_CONFIG=/root/gc2
check "GIT_CONFIG names a file with another core.sshCommand: no row differs" ""
git fetch -q git@github.com:acme/x.git 2>/dev/null; eq "and git really runs the account's ssh" "$(used_ssh)" work; unset GIT_CONFIG
export GIT_SSH=/bin/false; check "GIT_SSH is not shown: git ignores it when core.sshCommand is set" ""; unset GIT_SSH
gh_accounts alice; check "the account is logged out of gh: the row runs no gh, nothing differs" ""; eq "its actual" "$(act gh)" bob
eq "and gh itself refuses when used" "$(gh config get git_protocol 2>&1 >/dev/null)" "ndg: gh has no token for bob: no oauth token found for github.com account bob"; gh_accounts alice bob
export GH_HOST=github.com; check "GH_HOST=github.com: gh differs" "gh "; eq "its actual: GH_HOST" "$(act gh)" GH_HOST
nl='
'
eq "GH_HOST=GITHUB.COM, Gİthub.com (U+0130), github.com and a newline, acme.ghe.com, ghe.example: GH_HOST each" \
  "$(for h in GITHUB.COM Gİthub.com "github.com$nl" acme.ghe.com ghe.example; do GH_HOST=$h act gh; done | tr '\n' ' ')" "GH_HOST GH_HOST GH_HOST GH_HOST GH_HOST "
export GH_HOST=; check "GH_HOST empty: as unset, nothing differs" ""; unset GH_HOST
export GH_TOKEN=zzz GH_HOST=github.com; eq "GH_TOKEN and GH_HOST both: token" "$(act gh)" token; unset GH_TOKEN GH_HOST
export GH_TOKEN=zzz; check "GH_TOKEN in the shell" "gh "; eq "its actual" "$(act gh)" token; unset GH_TOKEN
export GITHUB_TOKEN=zzz; check "GITHUB_TOKEN in the shell" "gh "; eq "its actual" "$(act gh)" token; unset GITHUB_TOKEN
OLDPATH=$PATH; PATH=/usr/bin:/bin:/root/fake; check "gh in this shell is not the wrapper" "gh "; eq "its actual: none, nom-de-git hands gh nothing" "$(act gh)" none
eq "and with GH_HOST set: GH_HOST" "$(export GH_HOST=ghe.example; act gh)" GH_HOST; PATH=$OLDPATH
mv $G/places /root/places.away
eq "never applied, GH_HOST set: GH_HOST" "$(export GH_HOST=ghe.example; act gh)" GH_HOST
eq "never applied: none, nom-de-git hands gh nothing" "$(act gh)" none
mv /root/places.away $G/places
sed -i 's/bob@acme.example/bob@new.example/' $G/config.toml
check "the config was edited and apply not run" "email "; eq "expected is the config's, actual the old" "$(rep | awk -F'\t' '$1 == "email" { print $2 "/" $3 }')" bob@new.example/bob@acme.example
ndg apply; check "after apply" ""
git config user.email old@personal.example; export GH_TOKEN=zzz
check "two at once" "email gh "; unset GH_TOKEN; git config --unset user.email
: > /root/.gitconfig
check "the person's line is missing: every git channel differs; gh does not, the wrapper never reads that line" "name email signing ssh https "
eq "and nothing is empty" "$(act name)/$(act signing)/$(act ssh)/$(act gh)" none/off/ssh/bob
done_spike
