# Shared helpers. Every spike runs in a fresh container as root with HOME=/root, no network.
# MUTANT=N breaks the thing under test in the Nth way; the spike must then print a FAIL line and exit non-zero.
#
# The spikes prove the layout `ndg apply` generates. What runs as ndg is the binary
# verification/spikes/run.sh builds: /built/ndg, the shipped build, for a pass run; /built/ndg-break (tag
# ndgbreak) for a mutant run, which breaks the one thing NDG_BREAK names. It reads the person's config.toml
# and is the ONE writer of generated files. The helpers here only set a scene: they write the config.toml a
# person would write, make the key a person would make, and add the include line a person would add. Nothing
# here writes a generated file.
#   ~/.gitconfig                               the person's own settings, then the include line THEY added
#   ~/.config/nom-de-git/config.toml           written by the person
#   ~/.config/nom-de-git/gitconfig             generated: the path search as git rules
#   ~/.config/nom-de-git/places                generated: the same search as a plain list, for the gh wrapper
#   ~/.config/nom-de-git/<label>.gitconfig     generated: one per account, the full set of keys
#   ~/.config/nom-de-git/<label>.ssh_config    generated: its key for github.com only, then the person's own ssh config
#   ~/.config/nom-de-git/bin/gh                generated: a link to ndg, the gh wrapper
#   ~/.config/nom-de-git/ndg                   generated: a link to ndg, for git's credential helper
set -u
FAILS=0
eq() { # name actual expected
  if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1: got '$2', want '$3'"; FAILS=$((FAILS+1)); fi
}
done_spike() { [ "$FAILS" -eq 0 ] || exit 1; }
mutant() { [ "${MUTANT:-0}" = 1 ]; }
mut() { [ "${MUTANT:-0}" = "$1" ]; }       # mut N: the Nth way to break a spike (its header says `# MUTANTS: N`)
cd /root
NDG=/built/ndg; [ "${MUTANT:-0}" = 0 ] || NDG=/built/ndg-break
G=/root/.config/nom-de-git; STAGE=/root/.stage; TAB=$(printf '\t')
mkdir -p $G .config/gh .config/git .ssh bin fake $STAGE
ndg() { $NDG "$@"; }                       # `ndg` reports, `ndg apply` generates

# A stand-in named `ssh`, first on PATH, so git runs the generated sshCommand line as it is.
# It logs its arguments. If /root/srv exists it then serves the request from there (bare repos at
# /root/srv/<owner>/<repo>), so clone, fetch and push can really finish with no network; otherwise it fails.
cat > /root/fake/ssh <<'X'
#!/bin/sh
echo "$*" >> /root/ssh.log
[ -d /root/srv ] || exit 1
for last; do :; done
cd /root/srv && exec sh -c "$last"
X
chmod +x /root/fake/ssh
PATH=/root/fake:$PATH
ssh_line() { tail -1 /root/ssh.log 2>/dev/null; }           # full argument list of the last ssh call
used_ssh() { ssh_line | sed -n 's|^-F /root/\.config/nom-de-git/\([^ ]*\)\.ssh_config .*|\1|p'; } # account whose ssh settings git asked for
real_ssh() { /usr/bin/ssh -G "$@" 2>/dev/null | grep -E '^(identityfile|identitiesonly) ' | tr '\n' ' '; } # what the real ssh would offer, offline

# account LABEL EMAIL [LOGIN]: one block of the config the person will write (it is written by layout or
# generate). LOGIN defaults to LABEL. NAME=text is `name`, KEY=path is `key`, SSH_COMMAND=cmd is `ssh_command`.
# Unless KEY is given or NOKEY=1, it also makes ~/.ssh/nom-de-git-LABEL, as the person does once (nom-de-git never does).
account() {
  printf '%s\037%s\037%s\037%s\037%s\n' "${3:-$1}" "${NAME:-$1}" "$2" "${SSH_COMMAND:-}" "${KEY:-}" > "$STAGE/$1"
  [ -n "${KEY:-}${NOKEY:-}" ] || [ -f "/root/.ssh/nom-de-git-$1" ] || ssh-keygen -q -t ed25519 -N '' -C "$1" -f "/root/.ssh/nom-de-git-$1"
}
tq() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }   # a value inside a TOML string
# one_block LABEL FOLDERS(comma separated): the block as a person would type it
one_block() {
  if [ -f "$STAGE/$1" ]; then IFS=$(printf '\037') read -r _lg _nm _em _sc _ky < "$STAGE/$1" || true
  else _lg=$1; _nm=$1; _em=$1@example.test; _sc=; _ky=; fi
  printf '\n[%s]\ngithub = "%s"\nname = "%s"\nemail = "%s"\n' "$1" "$(tq "$_lg")" "$(tq "$_nm")" "$(tq "$_em")"
  [ -z "$_sc" ] || printf 'ssh_command = "%s"\n' "$(tq "$_sc")"
  [ -z "$_ky" ] || printf 'key = "%s"\n' "$(tq "$_ky")"
  if [ -n "$2" ]; then printf 'folders = ['; _sep=
    _oifs=$IFS; IFS=,; set -f; for _f in $2; do [ -n "$_f" ] && { printf '%s"%s"' "$_sep" "$(tq "$_f")"; _sep=', '; }; done; set +f; IFS=$_oifs
    printf ']\n'; fi
}
# generate DEFAULT 'LABEL|FOLDER,FOLDER'...: write the config with these blocks in THIS order, then run
# `ndg apply`. Blocks and entries may come in any order. Returns apply's exit code.
generate() {
  _d=$1; shift
  { printf 'default = "%s"\n' "$_d"; for _b; do one_block "${_b%%|*}" "${_b#*|}"; done; } > $G/config.toml
  ndg apply
}
# layout DEFAULT [folder:LABEL:DIR]...: the config for the accounts declared so far with account(), with
# these folders; then apply; then the person adds their include line.
#   PRE    text already in ~/.gitconfig above the line (default: none)
#   ENTRY  the file that gets the line (default ~/.gitconfig)
layout() {
  _ld=$1; shift; _args=
  for _sf in "$STAGE"/*; do [ -e "$_sf" ] || continue; _ll=$(basename "$_sf"); _lfo=
    for _lr; do case "$_lr" in "folder:$_ll:"*) _lfo="$_lfo,${_lr#folder:$_ll:}" ;; esac; done
    _args="$_args
$_ll|${_lfo#,}"
  done
  _oifs=$IFS; IFS='
'; set -f; set -- $_args; set +f; IFS=$_oifs
  generate "$_ld" "$@" || return $?
  person_adds_line
}
person_adds_line() {
  printf '%s' "${PRE:-}" > /root/.gitconfig
  printf '[include]\n  path = ~/.config/nom-de-git/gitconfig\n' >> "${ENTRY:-/root/.gitconfig}"
}
# What the PERSON does when their line is no longer last. nom-de-git never does it.
person_moves_line_last() {
  awk '{ if (held != "") { if (!(held ~ /^\[include\]/ && $0 ~ /nom-de-git\/gitconfig/)) print held; else { held = ""; next } }
         held = $0 } END { if (held != "") print held }' /root/.gitconfig | grep -v -F 'nom-de-git/gitconfig' > /root/.gitconfig.new
  printf '[include]\n  path = ~/.config/nom-de-git/gitconfig\n' >> /root/.gitconfig.new
  mv /root/.gitconfig.new /root/.gitconfig
}
line_last() { [ "$(git config --global --list | tail -1)" = "include.path=~/.config/nom-de-git/gitconfig" ] && echo last; } # by git's own listing
line_copies() { git config --global --get-all include.path | grep -c nom-de-git; }
# The keys every generated account file sets. A key missing from one would fall through to the default account's.
ACCOUNT_KEYS="user.name user.email user.signingkey gpg.format commit.gpgsign core.sshcommand credential.https://github.com.helper"
# picked [GIT-OPTIONS]: the account git picks where you stand (or with -C DIR): the label of the generated
# account file its user.email comes from. Nothing in an account file exists only to be read back by a spike.
picked() { git "$@" config --show-origin user.email | sed -n "s|^file:$G/\\(.*\\)\\.gitconfig$TAB.*|\\1|p"; }
# not_from REPO LABEL -> the keys whose value in effect in REPO does not come from LABEL's file, each with the file it does come from
not_from() {
  for _k in $ACCOUNT_KEYS; do
    _o=$(git -C "$1" config --show-origin --get-all "$_k" | tail -1 | cut -f1)
    [ "$_o" = "file:$G/$2.gitconfig" ] || printf '%s<-%s ' "$_k" "$_o"
  done
}
https_as() { printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 git -C "$1" credential fill 2>/dev/null | grep -E '^(username|password)=' | tr '\n' ' '; }

# gh's store, plain text as gh writes it with --insecure-storage. gh_accounts LOGIN...: those logged in, the first active.
gh_tok() { case $1 in alice) echo tokA ;; bob) echo tokB ;; carol) echo tokC ;; *) echo "tok-$1" ;; esac; }
gh_accounts() {
  { printf 'github.com:\n    git_protocol: ssh\n    users:\n'
    for _a; do printf '        %s:\n            oauth_token: %s\n' "$_a" "$(gh_tok "$_a")"; done
    printf '    user: %s\n    oauth_token: %s\n' "$1" "$(gh_tok "$1")"; } > /root/.config/gh/hosts.yml
  [ -f /root/.config/gh/config.yml ] || (cd / && /usr/bin/gh auth token >/dev/null 2>&1)   # gh writes its own config.yml on first use, as at login
}
gh_two_accounts() { gh_accounts alice bob; }
# gh_other_host LOGIN...: those logins also logged in to another host, ghe.example, with other tokens (ghe-LOGIN)
gh_other_host() { { printf 'ghe.example:\n    users:\n'; for _a; do printf '        %s:\n            oauth_token: ghe-%s\n' "$_a" "$_a"; done
  printf '    user: %s\n    oauth_token: ghe-%s\n' "$1" "$1"; } >> /root/.config/gh/hosts.yml; }

# The gh wrapper, the binary installed under the name gh in DIR.
gh_wrapper() { mkdir -p "$1"; cp $NDG "$1/gh"; }
# A logging layer in front of the real gh: records each call's arguments and the GH_TOKEN it was given.
gh_logged() {
  mkdir -p /root/real
  printf '#!/bin/sh\necho "$*|GH_TOKEN=${GH_TOKEN-unset}" >> /root/gh.log\nexec /usr/bin/gh "$@"\n' > /root/real/gh
  chmod +x /root/real/gh; PATH=/root/real:$PATH
}
gh_saw() { tail -1 /root/gh.log 2>/dev/null; }
as() { _d=$1; shift; (cd "$_d" && timeout 20 gh "$@" >/dev/null 2>&1); gh_saw | sed 's/.*GH_TOKEN=//'; } # the token gh was handed for a command run in a folder
