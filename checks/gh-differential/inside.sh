#!/bin/sh
# Runs inside the nom-de-git-spike container (no network, HOME=/root, everything thrown away afterwards).
# One seed per container. Environment: SEED, WRAPPER (path in the container), TAGS (1|0), KEEP (share of
# cases kept, default 1), SHARDS, VERBOSE, STALE (1: an unused tag is an error), LABEL.
unset GH_TOKEN GITHUB_TOKEN GH_REPO GH_HOST GH_CONFIG_DIR GH_ENTERPRISE_TOKEN GIT_DIR GIT_WORK_TREE
. /spikes/lib.sh
SEED=${SEED:-1}; TAGS=${TAGS:-1}; SHARDS=${SHARDS:-8}; VERBOSE=${VERBOSE:-0}; STALE=${STALE:-1}
W=/root/w; TAB=$(printf '\t'); US=$(printf '\037'); RS=$(printf '\036')
die() { echo "CHECK BROKEN (seed $SEED): $*"; exit 2; }
. /check/world.sh

# --- the wrapper under test, installed as `gh` first on PATH -------------------------------------------------
mkdir -p /root/wbin
cp "$WRAPPER" /root/wbin/gh || die "no wrapper at $WRAPPER"; chmod +x /root/wbin/gh
[ -z "${MUTANT:-}" ] || export NDG_BREAK=$MUTANT   # WRAPPER is then the break build, and this picks the break
# --- the logging layer: what the real gh is handed. One per shard, each with its own log. -------------------
# `gh auth ...` goes on to the real gh (token lookups and `auth status` need no network; setup-git would
# write ~/.gitconfig itself, so it is not run). Anything else is answered by the layer: a fixed line on
# stdout, a fixed line on stderr, exit 7. So every byte the caller sees beyond those is the wrapper's.
k=0; while [ $k -lt $SHARDS ]; do
  mkdir -p /root/real$k
  cat > /root/real$k/gh <<L
#!/bin/sh
{ printf '%s$RS%s$RS' "\${GH_TOKEN-<unset>}" "\${GITHUB_TOKEN-<unset>}"; _s=; for _a; do printf '%s%s' "\$_s" "\$_a"; _s='$US'; done; echo; } >> /root/w/log$k
case "\${1:-}:\${2:-}" in auth:setup-git) ;; auth:*) exec /usr/bin/gh "\$@" ;; esac
echo GH-STDOUT; echo GH-STDERR >&2; exit 7
L
  chmod +x /root/real$k/gh; k=$((k+1))
done
BASEPATH=$PATH

# --- the oracle's questions to git ----------------------------------------------------------------------------
# For each place: are we in a repo, and which account. In a repo that is the account whose email git has in
# effect there (`git config user.email`; world.sh gives each account the email LOGIN@example.test). Outside one
# it is git's answer for a new repo made right there (made, asked, removed), which is the path search:
# the listed folder nearest above the place, by whole folder names, else the default.
norm_remotes() { git config --get-regexp '^remote\..*\.url$' 2>/dev/null | while read -r _k _u; do
    case "$_u" in *github.com[:/]*) _u=${_u#*github.com[:/]}; printf '%s,' "${_u%.git}" ;; esac; done | tr A-Z a-z; }
: > $W/places.ans
while IFS=$TAB read -r id path kind byc rem desc; do
  cd "$path" || die "place $id missing"
  if git rev-parse --git-dir >/dev/null 2>&1; then inrepo=1; a=$(git config user.email); a=${a%@example.test}; r=$(norm_remotes); r=${r%,}
  else inrepo=0; git init -q .gs-probe; a=$(git -C .gs-probe config user.email); a=${a%@example.test}; rm -rf .gs-probe; r=; fi
  # the generator's world and git must agree, or the check itself is wrong
  [ "$a" = "$byc" ] || die "place $id: git says '$a', built to be '$byc'"
  [ "$inrepo" = "$([ $kind = repo ] && echo 1 || echo 0)" ] || die "place $id: in-repo is $inrepo, built as $kind"
  [ "${r:--}" = "$(printf %s "$rem" | tr A-Z a-z)" ] || die "place $id: remotes '$r', built as '$rem'"
  printf '%s\t%s\t%s\t%s\n' "$id" "$inrepo" "$a" "$r" >> $W/places.ans
done < $W/places.tsv
cd /
DFLT=$(GIT_DIR=/dev/null git config user.email); DFLT=${DFLT%@example.test}; [ "$DFLT" = alice ] || die "default is '$DFLT'"
awk -v seed="$SEED" -v keep="${KEEP:-1}" -f /check/gen.awk $W/places.tsv > $W/cases
# For each name a case puts where gh expects OWNER, as spelled: is it the login of an account, and whose.
# The rule never uses this. It is read only to describe a disagreement ("ran as the named account") and by
# the mutants, which do switch on it. Read from the generated account files, not from this world's table.
cut -f9 $W/cases | grep -v '^-$' | cut -d/ -f1 | sort -u > $W/named
: > $W/named.ans
while read -r o; do
  ol=$(printf %s "$o" | tr A-Z a-z); is=0; a=$DFLT
  for f in $G/*.gitconfig; do [ "$(git config -f "$f" user.email 2>/dev/null)" = "$ol@example.test" ] && { is=1; a=$ol; }; done
  printf '%s\t%s\t%s\n' "$o" $is "$a" >> $W/named.ans
done < $W/named
[ "$(cut -f2 $W/named.ans | sort -u | tr -d '\n')" = 01 ] || die "the cases name no account's login, or nothing else"
awk -v places=$W/places.ans -v named=$W/named.ans -v dflt="$DFLT" -f /check/oracle.awk $W/cases |
  awk -F'\t' 'NR==FNR { path[$1] = $2; next } { print $0 "\t" path[$2] }' $W/places.tsv - > $W/expected

# --- run every case through the wrapper and compare ---------------------------------------------------------
state() { md5sum /root/.config/gh/hosts.yml /root/.gitconfig $G/gitconfig $G/places $G/alice.gitconfig $G/bob.gitconfig $G/carol.gitconfig $G/alice.ssh_config $G/bob.ssh_config $G/carol.ssh_config $G/bin/gh $G/config.toml 2>&1; }
tree() { find /root -path /root/w -prune -o -type f -print0 | sort -z | xargs -0 md5sum | md5sum; find /root -path /root/w -prune -o -print | sort | md5sum; }
acct_of() { case $1 in tokA) echo alice ;; tokB) echo bob ;; tokC) echo carol ;; *) echo "?" ;; esac; }
set -f
try() { # try SECONDS: the case's command through the wrapper, given at most SECONDS; its exit code
  ( _t=$1; cd "$path" || exit 99
    case "$ghrepo" in -) ;; GH_HOST=*) GH_HOST=${ghrepo#GH_HOST=}; export GH_HOST ;; *) GH_REPO=$ghrepo; export GH_REPO ;; esac
    case $pre in GH_TOKEN) GH_TOKEN=preTok; export GH_TOKEN ;; GITHUB_TOKEN) GITHUB_TOKEN=preTok2; export GITHUB_TOKEN ;; esac
    IFS=$US; set -- $args; unset IFS
    exec timeout "$_t" gh "$@" > $O 2> $E < /dev/null )
}
shard() { # shard K FILE: run the cases in FILE; print one line per disagreement: id TAB outcome TAB detail
  k=$1; PATH=/root/wbin:/root/real$k:$BASEPATH; export PATH
  O=$W/out$k; E=$W/err$k; L=$W/log$k
  while IFS=$TAB read -r id place how label rel hv pre ghrepo named pin args kind EX ALT P N D inrepo out LST path; do
    : > $L
    try 20 2>/dev/null; rc=$?   # (the shell's own "Terminated" after a timeout goes to /dev/null)
    if [ $rc = 124 ] || [ $rc = 143 ]; then   # timed out: an overloaded machine, or a hang. Once more, longer.
      : > $L; try 120 2>/dev/null; rc=$?
      if [ $rc = 124 ] || [ $rc = 143 ]; then printf '%s\n' "$id" >> $W/timedout$k; continue; fi
    fi
    so=$(cat $O; echo .); so=${so%.}; se=$(cat $E; echo .); se=${se%.}
    ncall=0; gtok=; extra=; ghub=
    while IFS= read -r line; do
      t=${line%%"$RS"*}; rest=${line#*"$RS"}; g=${rest%%"$RS"*}; a=${rest#*"$RS"}
      if [ "$a" = "$args" ]; then ncall=$((ncall+1)); gtok=$t; ghub=$g
      else case "$a" in auth"$US"*) ;; *) extra=$a ;; esac; fi
    done < $L
    f() { printf '%s\t%s\t%s\n' "$id" "$1" "$2"; }
    case $pre in GITHUB_TOKEN) wanthub=preTok2 ;; *) wanthub='<unset>' ;; esac
    [ "$(state)" = "$STATE" ] || f state-changed "gh's store, ~/.gitconfig or nom-de-git's files changed"
    if [ -n "$extra" ]; then f args-changed "the real gh received: $(printf %s "$extra" | tr "$US" ' ')"; continue; fi
    [ $ncall -le 1 ] || f ran-twice "the real gh received the command $ncall times"
    if [ $kind = stop ]; then
      if [ $ncall -gt 0 ]; then f "ran-while-logged-out" "ran as $(acct_of "$gtok") ($gtok)"
      else [ $rc -ne 0 ] || f stop-exit-0 "stopped but exit 0"; [ -z "$so" ] || f noise-stdout "$so"; [ -n "$se" ] || f stop-silent "stopped without a message"; fi
      continue
    fi
    if [ $ncall -eq 0 ]; then f not-run "the real gh never received the command (exit $rc): $(printf %s "$se" | head -1)"; continue; fi
    [ "$ghub" = "$wanthub" ] || f github-token-changed "GITHUB_TOKEN was $ghub"
    case $kind in
      auth)
        [ "$gtok" = '<unset>' ] || f auth-token-injected "gh auth got GH_TOKEN=$gtok"
        ( cd "$path"; case "$ghrepo" in -) ;; GH_HOST=*) GH_HOST=${ghrepo#GH_HOST=}; export GH_HOST ;; *) GH_REPO=$ghrepo; export GH_REPO ;; esac
          IFS=$US; set -- $args; unset IFS; exec /root/real$k/gh "$@" > $O.ref 2> $E.ref < /dev/null ); rrc=$?
        ro=$(cat $O.ref; echo .); ro=${ro%.}; re=$(cat $E.ref; echo .); re=${re%.}
        [ "$so" = "$ro" ] || f noise-stdout "stdout differs from the real gh's"
        [ "$se" = "$re" ] || f noise-stderr "stderr differs from the real gh's: $(printf %s "$se" | head -1)"
        [ $rc -eq $rrc ] || f exit-code "exit $rc, the real gh gives $rrc"
        continue ;;
      preset)
        case $pre in GH_TOKEN) w=preTok ;; *) w='<unset>' ;; esac
        [ "$gtok" = "$w" ] || f preset-token-changed "GH_TOKEN was $gtok, want $w" ;;
      tok)
        GOT=$(acct_of "$gtok")
        if [ "$GOT" != "$EX" ] && [ "$GOT" != "$ALT" ]; then
          if [ "$gtok" = '<unset>' ]; then o=no-token
          elif [ "$GOT" = "$N" ] && [ "$LST" = 1 ]; then o=as-named-account; elif [ "$GOT" = "$P" ]; then o=as-place
          elif [ "$GOT" = "$D" ]; then o=as-default; else o=as-other; fi
          f "$o" "ran as $GOT; the rule says $EX$([ "$ALT" = - ] || echo " or $ALT")"
        fi ;;
    esac
    [ "$so" = "GH-STDOUT
" ] || f noise-stdout "$so"
    [ "$se" = "GH-STDERR
" ] || f noise-stderr "$(printf %s "$se" | grep -v '^GH-STDERR$' | head -1)"
    [ $rc -eq 7 ] || f exit-code "exit $rc, the real gh gave 7"
  done < "$2"
}
: > $W/fails
cp $W/hosts/all /root/.config/gh/hosts.yml
(cd / && /usr/bin/gh auth token >/dev/null 2>&1; /usr/bin/gh auth status >/dev/null 2>&1)  # anything the real gh writes on first use is written before the snapshot
T0=$(tree)
for hvar in all out-alice out-bob out-carol; do
  case $hvar in all) awk -F'\t' '$6=="all"' $W/expected ;; *) awk -F'\t' -v o="${hvar#out-}" '$6=="out" && $19==o' $W/expected ;; esac > $W/phase
  [ -s $W/phase ] || continue
  cp $W/hosts/$hvar /root/.config/gh/hosts.yml; STATE=$(state)
  k=0; while [ $k -lt $SHARDS ]; do
    awk -v k=$k -v n=$SHARDS 'NR%n==k' $W/phase > $W/phase$k
    shard $k $W/phase$k > $W/fails$k & k=$((k+1))
  done; wait
  k=0; while [ $k -lt $SHARDS ]; do cat $W/fails$k >> $W/fails; k=$((k+1)); done
done
cp $W/hosts/all /root/.config/gh/hosts.yml
[ "$(tree)" = "$T0" ] || printf 'TREE\ttree-changed\ta file under the home folder was added, removed or changed during the run\n' >> $W/fails

# --- report: one failure class per key WHERE/HOW/REL/STORE/OUTCOME, excused only by a named tag -------------
awk -F'\t' -v tagsfile=/check/tags.tsv -v usetags="$TAGS" -v verbose="$VERBOSE" -v seed="$SEED" -v label="${LABEL:-}" '
function glob(pat, s,  re) { re = pat; gsub(/[][().+^$|\\]/, "\\\\&", re); gsub(/\*/, ".*", re); gsub(/\?/, ".", re); return s ~ ("^" re "$") }
BEGIN { US = sprintf("%c", 31)
  while ((getline l < tagsfile) > 0) { if (l ~ /^#/ || l == "") continue; split(l, t, "\t"); nt++; tname[nt] = t[1]; tpat[nt] = t[2] } }
FILENAME == ARGV[1] { desc[$1] = $6; ppath[$1] = $2; next }
FILENAME == ARGV[2] { c[$1] = $0; ncase++; next }
{ id = $1; ntot++
  if (id == "TREE") { key = "any/any/-/all/tree-changed"; text = $3 }
  else { split(c[id], q, "\t")
    how = q[3]; if (q[4] != "-") how = how ":" q[4]
    rel = q[5]; if (q[20] == "0") rel = "unlisted" # the repo you are in, or its sibling, when its remote names no login of an account
    key = (q[18] ? "repo" : "outside") "/" how "/" rel "/" q[6] "/" $2
    cmd = q[11]; gsub(US, " ", cmd); pfx = ""
    if (q[8] ~ /^GH_HOST=/) pfx = q[8] " "; else if (q[8] != "-") pfx = "GH_REPO=" q[8] " "
    if (q[7] != "-") pfx = pfx q[7] "=... "
    text = "In " desc[q[2]] " (git says " q[15] (q[6] == "out" ? "; " q[19] " is logged out of gh" : "") "): `" pfx "gh " cmd "` -> " $3 }
  tag = ""
  if (usetags) for (i = 1; i <= nt; i++) if (glob(tpat[i], key)) { tag = tname[i]; used[tag]++; break }
  if (tag == "") { bad++; if (!(key in n) || length(text) < length(ex[key])) ex[key] = text; n[key]++ }
  else if (!(tag in tex) || length(text) < length(tex[tag])) tex[tag] = text }
END {
  printf "%sseed %s: %d cases, %d disagreements, %d not excused by a tag\n", (label == "" ? "" : label ": "), seed, ncase, ntot, bad
  for (k in n) printf "  FAIL %-58s x%-4d %s\n", k, n[k], ex[k]
  for (i = 1; i <= nt; i++) if (!(tname[i] in seen)) { seen[tname[i]] = 1
    if (used[tname[i]]) { printf "  excused by tag %-28s x%-4d%s\n", tname[i], used[tname[i]], (verbose ? " " tex[tname[i]] : ""); print "#TAG " tname[i] }
  }
  exit (bad ? 1 : 0) }' $W/places.tsv $W/expected $W/fails; rc=$?
# A case that timed out twice was not judged: say so apart from the disagreements, and fail the run.
: > $W/timeouts; k=0; while [ $k -lt $SHARDS ]; do cat $W/timedout$k >> $W/timeouts 2>/dev/null; k=$((k+1)); done
if [ -s $W/timeouts ]; then
  awk -F'\t' -v US="$US" 'NR==FNR { t[$1] = 1; next } $1 in t { n++; if (n == 1) { c = $11; gsub(US, " ", c); first = "`gh " c "` in " $NF } }
    END { printf "INFRA seed %s: %d cases timed out twice (20 s, then 120 s), so were not judged: an overloaded machine or a wrapper that hangs. First: %s\n", seed, n, first }' \
    seed="$SEED" $W/timeouts $W/expected
  exit 3
fi
exit $rc
