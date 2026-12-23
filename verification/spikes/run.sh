#!/bin/sh
# Runs every spike in its own throwaway container: no network, nothing mounted but this folder and the
# built binaries, read-only.
#   verification/spikes/run.sh               every numbered spike must pass
#   verification/spikes/run.sh --mutants     every numbered spike, broken on purpose, must fail (proves the spike can fail).
#                               "Caught" means an assertion failed: the spike printed a FAIL line and exited non-zero.
#                               A non-zero exit with no FAIL line is a crash, reported and counted as a failure.
#                               A spike whose header says `# MUTANTS: 2` is broken in each of its ways in turn.
#   verification/spikes/run.sh --doctor      both, plus isolation checks
#   verification/spikes/run.sh --candidates  the same two runs for candidates/*.sh only (ideas not yet in the design)
#   verification/spikes/run.sh SPIKE         one spike and its mutants: s07, s07-https-credential.sh or a path to it
# What runs as ndg is the binary this script first builds from the Go module (`go` on PATH; CGO_ENABLED=0,
# Linux, the image's architecture), twice: verification/.bin/ndg, the shipped build, for pass runs, and
# verification/.bin/ndg-break (tag ndgbreak) for mutant runs, which break the one thing NDG_BREAK names. verification/.bin/pty runs a command on a terminal.
cd "$(dirname "$0")" || exit 2
IMG=nom-de-git-spike
mode=${1:-pass}
[ $# -le 1 ] || { echo "run.sh: one argument at most, not: $*" >&2; exit 2; }
case $mode in
  pass|--mutants|--doctor|--candidates) set -- s[0-9]*.sh
    if [ "$mode" = --candidates ]; then set -- candidates/*.sh; [ -f "$1" ] || { echo "no candidates"; exit 0; }; fi ;;
  -*) echo "run.sh: unknown option $mode" >&2; exit 2 ;;
  *) want=$(basename "$mode"); spike=
     for f in s[0-9]*.sh candidates/*.sh; do case $(basename "$f") in "$want"|"$want"-*) spike=$f; break ;; esac; done
     [ -n "$spike" ] || { echo "run.sh: no spike $mode" >&2; exit 2; }
     set -- "$spike"; mode=one ;;
esac
docker image inspect $IMG >/dev/null 2>&1 || docker build -q -t $IMG . >/dev/null || exit 2
arch=$(docker image inspect -f '{{.Architecture}}' $IMG) || exit 2
(cd ../.. && export CGO_ENABLED=0 GOOS=linux GOARCH=$arch && go build -trimpath -o verification/.bin/ndg ./cmd/ndg &&
  go build -tags ndgbreak -trimpath -o verification/.bin/ndg-break ./cmd/ndg &&
  go build -trimpath -o verification/.bin/pty ./verification/pty) || exit 2
bin=$(cd ../.bin && pwd) || exit 2
one() { docker run --rm --network none -e MUTANT="$2" -v "$PWD:/spikes:ro" -v "$bin:/built:ro" $IMG sh "/spikes/$1"; }
# Containers run JOBS at a time: one per CPU of the Docker machine, at most one per 512 MB of its memory.
JOBS=${JOBS:-$(docker info -f '{{.NCPU}} {{.MemTotal}}' | awk '{ m = int($2 / 536870912); print (m < 1 ? 1 : m < $1 ? m : $1) }')}
tmp=$(mktemp -d) || exit 2; trap 'rm -rf "$tmp"' EXIT
# job SPIKE WAY FILE: one run, its verdict in FILE. No file, or one with no verdict, is a failure below.
job() {
  if [ "$2" = 0 ]; then
    if out=$(one "$1" 0 2>&1); then echo "PASS $1"; else echo "FAIL $1"; echo "$out"; fi
    return
  fi
  label=$1; [ "$(ways "$1")" -gt 1 ] && label="$1 (way $2)"
  if out=$(one "$1" "$2" 2>&1); then echo "MUTANT SURVIVED $label"
  elif printf '%s\n' "$out" | grep -q '^  FAIL '; then echo "mutant caught $label"
  else echo "MUTANT CRASHED $label"; printf '%s\n' "$out" | tail -5; fi
}
ways() { w=$(sed -n 's/^# MUTANTS: \([0-9]*\).*/\1/p' "$1"); echo "${w:-1}"; }
# The list: every pass run, then every mutant, one "SPIKE WAY" a line.
{ if [ "$mode" != --mutants ]; then for s; do echo "$s 0"; done; fi
  if [ "$mode" != pass ]; then for s; do m=1; while [ $m -le "$(ways "$s")" ]; do echo "$s $m"; m=$((m+1)); done; done; fi
} > "$tmp/list"
# JOBS workers, each taking every JOBS-th line.
w=0
while [ $w -lt "$JOBS" ]; do
  ( n=0; while read -r s m; do [ $((n % JOBS)) = $w ] && job "$s" "$m" > "$tmp/$n" < /dev/null; n=$((n+1)); done < "$tmp/list" ) &
  w=$((w+1))
done
wait
rc=0; n=0; total=$(wc -l < "$tmp/list")
while [ $n -lt "$total" ]; do
  cat "$tmp/$n" 2>/dev/null
  case $(head -1 "$tmp/$n" 2>/dev/null) in "PASS "*|"mutant caught "*) ;; "") echo "NO VERDICT $(sed -n "$((n+1))p" "$tmp/list")"; rc=1 ;; *) rc=1 ;; esac
  n=$((n+1))
done
if [ "$mode" = --doctor ]; then
  docker run --rm --network none $IMG sh -c '! wget -q -T 2 -O- http://example.com >/dev/null 2>&1 && test ! -e /Users && test "$(ls -A /root)" = ""' \
    && echo "isolated: no network, no host home, empty HOME" || { echo "ISOLATION BROKEN"; rc=1; }
fi
exit $rc
