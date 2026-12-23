# CLAIM: outside a repo `ndg` prints two lines: the account a repo made or cloned here would get,
# with the folder the search stopped at, and the gh line. No name, email, signing, ssh or https line, and
# nothing on stderr. What it says about gh is what the wrapper really does there; it runs no gh, so a
# logged-out account shows only when gh is used.
# MUTANT: the report does not search and reports the default.
. /spikes/lib.sh
account home me@home alice; account work me@work bob; account client me@client carol
gh_accounts alice bob carol
mkdir -p cl/deep 'My Code' plain
layout home 'folder:work:~/My Code' 'folder:client:~/cl'
gh_logged; PATH=$G/bin:$PATH
rep() { (cd "$1" && if mutant; then NDG_BREAK=walk-default ndg; else ndg; fi 2>/root/err); }
eq "in client's folder" "$(rep cl)" "account${TAB}client${TAB}/root/cl
gh${TAB}carol${TAB}carol"
eq "nothing on stderr, exit 0"       "$(wc -c < /root/err | tr -d ' ')/$(rep cl >/dev/null; echo $?)" 0/0
eq "a folder deeper inside it"       "$(rep cl/deep | head -1)" "account${TAB}client${TAB}/root/cl"
eq "a folder with a space"           "$(rep 'My Code' | tr '\n' '|')" "account${TAB}work${TAB}/root/My Code|gh${TAB}bob${TAB}bob|"
eq "a plain folder: the default"     "$(rep plain | tr '\n' '|')" "account${TAB}home${TAB}default|gh${TAB}alice${TAB}alice|"
eq "the wrapper really hands gh that account there" "$(as cl repo list)/$(as 'My Code' repo list)/$(as plain repo list)" tokC/tokB/tokA
git init -q cl/new
eq "and a repo made there really gets it"            "$(picked -C cl/new)" client
gh_accounts alice bob
eq "the account is logged out: the row still names carol, exit 0" "$(rep cl | tail -1)/$(rep cl >/dev/null; echo $?)" "gh${TAB}carol${TAB}carol/0"
eq "and gh itself refuses when used there" "$(cd cl && gh repo list 2>&1 >/dev/null)" "ndg: gh has no token for carol: no oauth token found for github.com account carol"
done_spike
