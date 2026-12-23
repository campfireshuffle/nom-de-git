# CLAIM: git asking for an https credential (as every https fetch and push does) and an ssh fetch write
# nothing of the person's or of nom-de-git's. No push is run here: there is no server. Git's credential helper asks
# `gh` for the account's token; on the shipped layout that `gh` is nom-de-git's wrapper, which passes
# `gh auth token` straight through. After many credential requests, one after another and at the same
# time, ~/.gitconfig is the same file (same inode) with the same bytes, and git got the place's account's
# token every time. An ssh fetch changes neither ~/.gitconfig nor a generated file.
# MUTANT: a wrapper that rewrites ~/.gitconfig after every `gh auth` command.
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
PRE='[user]
  email = old@global
' layout alice 'folder:bob:~/work'
mkdir -p work; git init -q work/r; git -C work/r remote add origin https://github.com/acme/x
PATH=$G/bin:$PATH
mutant && export NDG_BREAK=auth-rewrites-gitconfig
eq "gh is the wrapper" "$(command -v gh)" $G/bin/gh
state() { echo "$(stat -c %i .gitconfig) $(cksum < .gitconfig)"; }
ln .gitconfig /root/gc.pin   # a second name for the file, so a rewrite cannot free its inode number and get it back
before=$(state)
i=0; bad=0
while [ $i -lt 40 ]; do [ "$(https_as work/r)" = "username=bob password=tokB " ] || bad=$((bad+1)); i=$((i+1)); done
eq "40 credential requests in a row all got bob's token" "$bad" 0
eq "~/.gitconfig is the same file with the same bytes"   "$(state)" "$before"
i=0; while [ $i -lt 30 ]; do https_as work/r > /root/par.$i & i=$((i+1)); done; wait
eq "30 at the same time all got bob's token" "$(cat /root/par.* | grep -o 'username=bob password=tokB' | wc -l | tr -d ' ')" 30
eq "~/.gitconfig is still the same file with the same bytes" "$(state)" "$before"
git init -q work/rs; git -C work/rs remote add origin git@github.com:acme/y.git
files() { cksum .gitconfig $G/*.gitconfig $G/*.ssh_config $G/config.toml; }; f0=$(files)
git -C work/rs fetch -q 2>/dev/null; git -C work/rs fetch -q 2>/dev/null
eq "an ssh fetch has ssh read the account's file and changes no file" "$(used_ssh)/$([ "$(files)" = "$f0" ] && echo same)" bob/same
done_spike
