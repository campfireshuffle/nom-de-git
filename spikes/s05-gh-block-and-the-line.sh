# CLAIM (a fact about gh that decides when the person adds their line): `gh auth setup-git`, which
# `gh auth login` also runs for https, updates its credential block where it already is and otherwise
# appends it at the end of ~/.gitconfig. So when the person logged in with gh BEFORE adding nom-de-git's
# line, gh's block sits before the line, the account's helper wins, and later logins leave the line last.
# Added the other way round, gh's block lands after the line and https follows gh's active account.
# `gh auth setup-git` stands in for what a login writes; the login itself needs GitHub.
# MUTANT: the line is added first and the login comes after.
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
mkdir -p work; git init -q work/r; git -C work/r remote add origin https://github.com/acme/x
if mutant; then layout alice 'folder:bob:~/work'; /usr/bin/gh auth setup-git
else : > .gitconfig; /usr/bin/gh auth setup-git; PRE="$(cat .gitconfig)
" layout alice 'folder:bob:~/work'; fi
eq "the line is there once"                                "$(line_copies)" 1
eq "gh's block is before it: the line is the last setting" "$(line_last)" last
eq "https is the picked account"                           "$(https_as work/r)" "username=bob password=tokB "
eq "nothing of bob's is overridden"                        "$(not_from work/r bob)" ""
/usr/bin/gh auth setup-git                                 # a later login, by anyone
eq "after a later gh auth setup-git: gh's block is there once" "$(git config --global --get-all credential.https://github.com.helper | grep -c 'auth git-credential')" 1
eq "the line is still the last setting"                    "$(line_last)" last
eq "https is still the picked account"                     "$(https_as work/r)" "username=bob password=tokB "
done_spike
