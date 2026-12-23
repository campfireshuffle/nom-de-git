# CLAIM: the three samples in docs/ARCHITECTURE.md are what `ndg` prints, byte for byte, for the config the
# document shows: in a clean repo, in a repo with one difference, and outside a repo. The samples live in
# verification/spikes/samples/ exactly as the document prints them, with the home folder written /home/you; this
# container's home is /root, so /root is rewritten to /home/you before comparing and nothing else is.
# MUTANT: the report prints the label where the name belongs.
. /spikes/lib.sh
cp /spikes/samples/config.toml $G/config.toml
for l in personal work; do ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/nom-de-git-$l; done   # the person made these
gh_two_accounts
ndg apply; person_adds_line
PATH=$G/bin:$PATH
mutant && export NDG_BREAK=name-is-label
mkdir -p work/acme-api; git init -q work/acme-api
show() { (cd "$1" && $NDG 2>&1 | sed 's|/root|/home/you|g'); }
eq "a clean repo"              "$(show work/acme-api)" "$(cat /spikes/samples/clean.txt)"
git -C work/acme-api config user.email old@personal.example
eq "a repo with one difference" "$(show work/acme-api)" "$(cat /spikes/samples/difference.txt)"
eq "its exit code"             "$(cd work/acme-api && $NDG >/dev/null 2>&1; echo $?)" 1
eq "outside a repo"            "$(show work)" "$(cat /spikes/samples/outside.txt)"
done_spike
