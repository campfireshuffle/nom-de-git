# CLAIM: the gh wrapper and the report decide a place with ONE search over the list `apply`
# generated, never over ~/.gitconfig. So the report's gh line is what gh is really handed: in and outside
# a repo, in a listed folder and a default place, with the person's include line in place AND with it
# missing (then the git rows differ and the gh row does not). Before anything was ever applied the wrapper
# passes gh through untouched, and the report says nom-de-git hands gh nothing: none.
# MUTANTS: 2
#   1 the report works out gh by a second reading: it asks git   2 the wrapper asks git, which needs the line
. /spikes/lib.sh
account home me@home alice; account work me@work bob
gh_accounts bob alice                       # gh's own active account is bob; the default account will be alice's
mkdir -p work plain; git init -q work/r; git init -q plain/r
# both mutants "ask git": they take the login named in the https helper git has in effect here
mut 1 && export NDG_BREAK=report-asks-git
row() { (cd "$1" && $NDG 2>/dev/null | awk -F'\t' '$1 == "gh" { print $2 "/" $3 }'); }
tokof() { case $1 in none) echo unset ;; *) gh_tok "$1" ;; esac; }
# never applied: a config exists, nothing is generated, a wrapper is on PATH anyway
{ printf 'default = "home"\n'; one_block home ''; one_block work '~/work'; } > $G/config.toml
gh_logged; gh_wrapper /root/bin; PATH=/root/bin:$PATH
eq "never applied: the wrapper hands gh no token, so gh is its own active account" "$(as plain repo list)/$(cd plain && gh auth token)" unset/tokB
eq "never applied: the report says nom-de-git hands gh nothing (expected alice, actual none)" "$(row plain)" alice/none
# applied, the person's line in place
ndg apply; person_adds_line; mv /root/bin/gh /root/bin/gh.away; PATH=$G/bin:$PATH   # one wrapper on PATH, the generated one
mut 2 && export NDG_BREAK=wrapper-asks-git
same() { bad=; for d in plain work plain/r work/r; do a=$(row "$d"); [ "$(as "$d" repo list)" = "$(tokof "${a#*/}")" ] || bad="$bad $d"; done; echo "$bad"; }
eq "line in place: the gh row is the token gh was handed, in four places" "$(same)" ""
eq "line in place: the rows" "$(row plain) $(row work) $(row plain/r) $(row work/r)" "alice/alice bob/bob alice/alice bob/bob"
# the person's line is missing
: > /root/.gitconfig
eq "line missing: the gh row is still the token gh was handed, in four places" "$(same)" ""
eq "line missing: the gh rows are still the place's account" "$(row plain) $(row work) $(row plain/r) $(row work/r)" "alice/alice bob/bob alice/alice bob/bob"
eq "line missing, outside a repo: nothing differs, exit 0" "$(cd work && $NDG >/dev/null 2>&1; echo $?)" 0
eq "line missing, in a repo: the git rows differ and gh does not" "$(cd work/r && $NDG 2>/dev/null | awk -F'\t' 'NR>1 && $2!=$3 { printf "%s ", $1 }')" "name email signing ssh https "
done_spike
