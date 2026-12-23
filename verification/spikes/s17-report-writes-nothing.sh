# CLAIM: `ndg` only reports. Run as an ordinary user, in every state below, it creates, changes and
# removes no file under the home folder: not a generated file, not a key, not gh's store, not ~/.gitconfig,
# not the repo. It works with no network. Unless the config is refused, stderr is empty; when it is refused,
# stdout is empty, stderr is one `ndg: ...` line and the exit code is 2.
# It runs no gh at all: here /usr/bin/gh, the real gh the wrapper and any direct call reach, logs every call,
# and no state may log one. So gh's own folder stays as it is even where any gh run would rewrite it:
# config.yml missing, empty, or without its `version: "1"` line.
# MUTANTS: 2   (1: the report leaves a file behind; 2: the report runs gh)
. /spikes/lib.sh
NAME='Alice Example' account personal alice@home.example alice; NAME='Bob Example' account work bob@acme.example bob
gh_two_accounts
mkdir -p work plain; git init -q work/r
mut 1 && export NDG_BREAK=leaves-a-file
mut 2 && export NDG_BREAK=runs-gh
adduser -D u 2>/dev/null
# the real gh, logging: every call by anyone, through the wrapper or by its full path, lands in /tmp/gh-calls
mv /usr/bin/gh /usr/bin/gh.real; printf '#!/bin/sh\necho "$*" >> /tmp/gh-calls\nexec /usr/bin/gh.real "$@"\n' > /usr/bin/gh; chmod 755 /usr/bin/gh
snap() { find /root -exec stat -c '%n %i %s %Y %a' {} + | sort; find /root -type f -exec cksum {} + | sort; }
# look NAME DIR WANT-EXIT [ENV...]: run the report as the ordinary user in DIR; nothing under /root may change,
# and gh is never run
look() { _n=$1; _d=$2; _w=$3; shift 3
  chown -R u /root; : > /tmp/gh-calls; chmod 666 /tmp/gh-calls; sleep 1; snap > /tmp/before
  su u -c "cd '$_d' && HOME=/root PATH=$G/bin:/root/fake:/usr/bin:/bin $* $NDG" > /tmp/out 2> /tmp/err; _rc=$?
  snap > /tmp/after
  eq "$_n: exit $_w, nothing under the home folder changed, no gh run" "$_rc/$(cmp -s /tmp/before /tmp/after && echo same || diff /tmp/before /tmp/after | head -3)/gh calls $(wc -l < /tmp/gh-calls | tr -d ' ')" "$_w/same/gh calls 0"; }
quiet() { eq "$1: nothing on stderr" "$(wc -c < /tmp/err | tr -d ' ')" 0; }
: > /root/.gitconfig
printf 'default = "personal"\n' > $G/config.toml
look "before any config block" /root/work/r 2
eq "refused: stdout empty, one line on stderr" "$(wc -c < /tmp/out | tr -d ' ')/$(cat /tmp/err)" "0/ndg: config.toml line 1: there is no account block"
layout personal 'folder:work:~/work'; ndg apply
look "a clean repo" /root/work/r 0;                         quiet "a clean repo"
eq "and it said something" "$(wc -l < /tmp/out | tr -d ' ')" 7
look "outside a repo" /root/plain 0;                        quiet "outside a repo"
rm /root/.config/gh/config.yml
look "gh has no config.yml" /root/work/r 0;                 quiet "no config.yml"
look "gh has no config.yml, gh not the wrapper" /root/work/r 1 PATH=/root/fake:/usr/bin:/bin; quiet "no config.yml, no wrapper"
eq "and gh's folder still holds only hosts.yml" "$(ls /root/.config/gh)" hosts.yml
: > /root/.config/gh/config.yml
look "gh's config.yml is empty" /root/work/r 0;             quiet "empty config.yml"
printf 'git_protocol: https\n' > /root/.config/gh/config.yml
look "gh's config.yml has no version line" /root/work/r 0;  quiet "config.yml without version"
eq "and it still holds only what the person wrote" "$(cat /root/.config/gh/config.yml)" "git_protocol: https"
rm /root/.config/gh/config.yml
gh_accounts alice bob
cp work/r/.git/config /root/repo.config; printf '[user]\n\temail = old@x\n' >> work/r/.git/config
look "a repo with a difference" /root/work/r 1;             quiet "a repo with a difference"
cat /root/repo.config > work/r/.git/config
look "GH_TOKEN preset" /root/work/r 1 GH_TOKEN=zzz;         quiet "GH_TOKEN preset"
gh_accounts alice
look "the account logged out" /root/work/r 0;               quiet "the account logged out"
gh_accounts alice bob
sed -i 's/bob@acme.example/bob@new.example/' $G/config.toml
look "the config edited, apply not run" /root/work/r 1;     quiet "stale files"
eq "the generated file still has the old value" "$(grep -c 'bob@acme.example' $G/work.gitconfig)" 1
(cd /root/.config/nom-de-git && find . ! -name config.toml ! -name . -delete)
look "no generated file at all" /root/work/r 1;             quiet "no generated file"
eq "and none was made" "$(ls $G)" config.toml
mkdir /root/away; mv /root/.ssh/nom-de-git-work /root/.ssh/nom-de-git-work.pub /root/away/; ndg apply
look "the account has no key" /root/work/r 1;               quiet "no key"
eq "and none was made" "$(ls /root/.ssh | grep -c work)" 0
: > /root/.gitconfig
look "the person's line is missing" /root/work/r 1;         quiet "line missing"
done_spike
