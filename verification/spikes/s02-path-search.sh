# CLAIM: picking is a path search over the folders listed in config.toml. Start at the folder you are in
# (for a repo, where it lives); if an account lists that folder, that is the identity; otherwise go up one
# folder and look again; at the top, the default. There is no marker file in any folder.
# Three things must give that same answer everywhere: git, from the generated rules, for a repo in the
# place reached by its real path; the gh wrapper, for a command typed in the place outside a repo; and the
# report's first line. (The one difference, a repo entered through a link inside a listed folder, is asserted
# at the end as a limit.)
# This spike walks upward ITSELF over a hand-written list of the listed folders and compares all three with
# its own answer, in nested, deep, sibling-prefix (~/ws against ~/wsx) and linked places.
# MUTANTS: 3
#   1 the generator writes folder rules deep to shallow   2 the report does not search: it reports the default
#   3 the wrapper ignores the folder outside a repo
. /spikes/lib.sh
account alice me@home; account bob me@work; account carol me@side
gh_accounts alice bob carol
mkdir -p work/x/y work/oss/deep/er ws wsx/sub store/sub a/b/c/d/e/f plain; ln -s /root/store /root/lnk
mut 1 && export NDG_BREAK=deep-first
layout alice 'folder:bob:~/work,~/lnk' 'folder:carol:~/work/oss,~/ws,~/a/b/c/d'
mut 1 && unset NDG_BREAK
mut 3 && export NDG_BREAK=no-place
gh_logged; PATH=$G/bin:$PATH
rep() { if mut 2; then NDG_BREAK=walk-default ndg; else ndg; fi; }
# the listed folders by their real paths, written by hand: the search below reads nothing nom-de-git made
printf '/root/work\tbob\n/root/store\tbob\n/root/work/oss\tcarol\n/root/ws\tcarol\n/root/a/b/c/d\tcarol\n' > /root/listed
walk() { _p=$1; while :; do _l=$(awk -F'\t' -v p="$_p" '$1 == p { print $2 }' /root/listed)
    [ -n "$_l" ] && { printf '%s\t%s\n' "$_l" "$_p"; return; }; [ "$_p" = / ] && break; _p=$(dirname "$_p"); done; printf 'alice\tdefault\n'; }
bad_git=; bad_gh=; bad_rep=; n=0
for d in /root /root/plain /root/work /root/work/x/y /root/work/oss /root/work/oss/deep/er /root/ws /root/wsx /root/wsx/sub \
         /root/lnk /root/lnk/sub /root/store/sub /root/a /root/a/b/c /root/a/b/c/d /root/a/b/c/d/e/f /; do
  n=$((n+1)); want=$(walk "$(readlink -f "$d")"); wl=${want%%"$TAB"*}; wf=${want#*"$TAB"}
  [ "$(as "$d" repo list)" = "$(gh_tok "$wl")" ] || bad_gh="$bad_gh $d"
  [ "$(cd "$d" && rep 2>&1 | head -1)" = "account$TAB$wl$TAB$wf" ] || bad_rep="$bad_rep $d"
  [ "$d" = / ] && continue
  git init -q "$d/probe-repo"; [ "$(picked -C "$d/probe-repo")" = "$wl" ] || bad_git="$bad_git $d"
  [ "$(cd "$d/probe-repo" && rep 2>&1 | head -1)" = "account$TAB$wl$TAB$wf" ] || bad_rep="$bad_rep $d/probe-repo"
  rm -rf "$d/probe-repo"
done
eq "places searched" "$n" 17
eq "git, for a repo in each place, equals the upward search"        "$bad_git" ""
eq "the gh wrapper, outside a repo in each place, equals it"        "$bad_gh" ""
eq "the report's first line, in and outside a repo, equals it"      "$bad_rep" ""
eq "nested: ~/work/oss/deep/er stops at ~/work/oss"                 "$(walk /root/work/oss/deep/er)" "carol${TAB}/root/work/oss"
eq "sibling prefix: ~/wsx/sub is not under ~/ws"                    "$(walk /root/wsx/sub)" "alice${TAB}default"
eq "no marker file was written in any folder"                       "$(find /root/work /root/ws /root/a /root/store /root/plain -type f | tr '\n' ' ')" ""
# A stated LIMIT, not a behaviour nom-de-git adds: git also tries a listed folder against the path as typed.
# So a repo reached THROUGH a link that sits inside a listed folder gets that folder's account when entered
# that way, though by its real path it is another's. The report run there shows it: the four git rows
# differ (gh does not: the wrapper searches the real path, so gh there runs as the real path's account), exit 1.
ln -s /root/plain /root/work/out; git init -q /root/plain/r2
eq "limit: by its real path the repo is the default's"               "$(cd /root/plain/r2 && picked)" alice
eq "limit: entered through a link inside bob's folder, git says bob" "$(cd /root/work/out/r2 && picked)" bob
eq "limit: the report there searches the real path, so rows differ and it exits 1" \
   "$(cd /root/work/out/r2 && ndg 2>/dev/null | head -1)/$(cd /root/work/out/r2 && ndg 2>/dev/null | awk -F'\t' 'NR>1 && $2!=$3' | grep -c .)/$(cd /root/work/out/r2 && ndg >/dev/null 2>&1; echo $?)" "account${TAB}alice${TAB}default/5/1"
eq "limit: gh there follows the real path's account"                 "$(as /root/work/out/r2 repo list)" tokA
done_spike
