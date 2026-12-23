# CLAIM: a place has exactly one identity, and the gh wrapper gives gh that identity's token and reads
# nothing else. In a repo it is the account git picks for that repo; outside one, the nearest listed folder
# above, else the default. A command that names another account's repo, by -R (in any spelling), --repo,
# GH_REPO, a pasted link or a bare owner/name, runs as the place's account all the same, and every argument
# reaches gh untouched. `git clone` follows the same rule: where you clone decides.
# verification/gh-differential holds the same rule against git over thousands of generated command lines.
# MUTANT: the wrapper honours -R (a named owner switches the account).
. /spikes/lib.sh
account alice me@home; account bob me@work; account carol me@side
gh_accounts alice bob carol
layout alice 'folder:bob:~/work' 'folder:carol:~/side'
gh_logged; PATH=$G/bin:$PATH
mutant && export NDG_BREAK=honours-R
six() { # six PLACE OWNER/NAME -> the account gh ran as for each way of naming that repo
  printf '%s/' "$(as "$1" pr list -R "$2")" "$(as "$1" pr list -R="$2")" "$(as "$1" pr list --repo="$2")" \
    "$(GH_REPO=$2 as "$1" pr list)" "$(as "$1" pr view "https://github.com/$2/pull/5")"; as "$1" repo view "$2"; }
mkdir -p plain work side
git init -q blog; git -C blog remote add origin git@github.com:alice/blog.git
git init -q work/api; git -C work/api remote add origin git@github.com:acme/api.git
eq "in a repo outside every folder, no repo named: the default" "$(as blog pr list)" tokA
eq "there, naming acme/api six ways"                      "$(six blog acme/api)" tokA/tokA/tokA/tokA/tokA/tokA
eq "in a repo in bob's folder, no repo named: git's answer" "$(as work/api pr list)/$(picked -C work/api)" tokB/bob
eq "there, naming alice/dots six ways"                    "$(six work/api alice/dots)" tokB/tokB/tokB/tokB/tokB/tokB
eq "in carol's folder, outside a repo, naming acme/api six ways" "$(six side acme/api)" tokC/tokC/tokC/tokC/tokC/tokC
eq "gh repo clone acme/x: in bob's folder as bob, in a plain folder as the default" "$(as work repo clone acme/x)/$(as plain repo clone acme/x)" tokB/tokA
(cd plain && git clone -q git@github.com:acme/x.git 2>/dev/null); a=$(used_ssh); (cd work && git clone -q git@github.com:acme/x.git 2>/dev/null)
eq "git clone of it follows the same rule"                "$a/$(used_ssh)" alice/bob
as blog pr list -R acme/api --json number >/dev/null
eq "every argument reaches gh untouched"                  "$(gh_saw)" "pr list -R acme/api --json number|GH_TOKEN=tokA"
done_spike
