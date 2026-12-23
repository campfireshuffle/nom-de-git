#!/bin/sh
# Cheap deterministic checks on docs/ARCHITECTURE.md, the design. No Docker needed.
#   verification/design.sh                 lint + print the surface counts
#   verification/design.sh --against REV   also fail if any surface count grew since git revision REV
cd "$(dirname "$0")/.." || exit 2
D=docs/ARCHITECTURE.md
rc=0

# 1. Every spike tag cited exists; every spike is cited.
for t in $(grep -o '\[s[0-9][0-9]\]' $D | sort -u | tr -d '[]'); do
  ls verification/spikes/$t-*.sh >/dev/null 2>&1 || { echo "LINT cited spike $t does not exist"; rc=1; }
done
for f in verification/spikes/s[0-9]*.sh; do
  t=$(basename "$f" | cut -c1-3)
  grep -q "\[$t\]" $D || { echo "LINT spike $t is not cited by the design"; rc=1; }
done

# 2. Surface counts: list items under each "### " heading inside "## Surface".
counts() {
  awk '
    /^## /  { insurf = ($0 == "## Surface") }
    /^### / { if (insurf) h = substr($0, 5) }
    /^- /   { if (insurf && h != "") n[h]++ }
    END     { for (k in n) printf "%s=%d\n", k, n[k] }' "$1" | sort
  printf 'words=%d\n' "$(wc -w < "$1")"
}
counts $D > /tmp/nom-de-git-counts.$$
cat /tmp/nom-de-git-counts.$$

if [ "${1:-}" = --against ]; then
  # before it moved to docs/, the design was DESIGN.md
  git show "$2:$D" > /tmp/nom-de-git-old.$$ 2>/dev/null || git show "$2:DESIGN.md" > /tmp/nom-de-git-old.$$ 2>/dev/null ||
    { echo "no $D or DESIGN.md at $2"; exit 2; }
  counts /tmp/nom-de-git-old.$$ > /tmp/nom-de-git-oldc.$$
  while IFS='=' read -r k v; do
    old=$(grep "^$k=" /tmp/nom-de-git-oldc.$$ | cut -d= -f2); old=${old:-0}
    if [ "$k" = words ]; then
      [ "$v" -gt $((old + old / 10)) ] && echo "GREW words $old -> $v (more than 10%)" && rc=1
    else
      [ "$v" -gt "$old" ] && echo "GREW '$k' $old -> $v" && rc=1
    fi
  done < /tmp/nom-de-git-counts.$$
  # before they moved to verification/spikes/, the spikes were in spikes/
  n_now=$(ls verification/spikes/s[0-9]*.sh | wc -l)
  n_was=$(git ls-tree --name-only "$2" verification/spikes/ spikes/ | grep -c 'spikes/s[0-9]')
  [ "$n_now" -lt "$n_was" ] && echo "PROOFS SHRANK $n_was -> $n_now spikes" && rc=1
fi
rm -f /tmp/nom-de-git-*.$$
exit $rc
