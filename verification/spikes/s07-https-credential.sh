# CLAIM: for https remotes, the credential helper in each generated account file hands git that account's
# token. https is not rewritten to ssh. The helper is ndg itself, by its full path, and ndg finds the real gh:
# on PATH, beside ndg, or where gh usually is. So it works from Homebrew, cron and desktop apps, which run git
# with a PATH that has no gh. The reset line `helper =` comes first. When the account has no token, or there is
# no gh, the helper hands git nothing at all (never a username with an empty password) and says why on
# stderr. It asks for the github.com token by name: a GH_HOST naming another host, where the account has
# another token, changes nothing, and an account logged in to another host only gets nothing. A helper of the
# person's own, read after the include line, is not asked for a credential when this helper answers, and is when
# it hands git nothing (git still tells every helper to store one). When gh has no token for the account, the
# helper asks GitHub, through gh, whose token GH_TOKEN is, and hands it to git only when it is the account's
# (letter case aside). That gh gets the full URL of GitHub's API, and neither the person's gh config nor their pager. The one line says whose
# the token is, or that it could not be checked. A stored token wins, and GitHub is then not asked. With no gh,
# the line says only that. A stand-in answers for GitHub, which these containers cannot reach.
# MUTANTS: 10   (1: no reset line; 2: a helper that answers with a username and an empty password;
#               3: a helper that does not name github.com, so GH_HOST or gh's default host picks the host;
#               4: a helper that answers with no username, so git asks the next helper;
#               5: a helper that tells git to stop when it has no token, so the person's helper is never asked;
#               6: a helper that looks for gh on PATH alone; 7: a helper that never uses GH_TOKEN;
#               8: one that uses it without asking whose it is; 9: one that prefers it to the stored token;
#               10: one that lets the check inherit the person's environment)
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
layout alice 'folder:bob:~/work/'
mut 1 && sed -i '/^  helper =$/d' $G/alice.gitconfig $G/bob.gitconfig
mut 2 && export NDG_BREAK=credential-empty
mut 3 && export NDG_BREAK=no-hostname
mut 4 && export NDG_BREAK=credential-no-username
mut 5 && export NDG_BREAK=credential-quits
mut 6 && export NDG_BREAK=gh-on-path-only
mut 7 && export NDG_BREAK=credential-ignores-GH_TOKEN
mut 8 && export NDG_BREAK=credential-trusts-GH_TOKEN
mut 9 && export NDG_BREAK=credential-prefers-GH_TOKEN
mut 10 && export NDG_BREAK=credential-checks-with-own-env
eq "the account file has the reset line first" "$(git config -f $G/bob.gitconfig --get-all 'credential.https://github.com.helper' | head -1)" ""
PATH=$G/bin:$PATH   # the shipped layout: `gh` is the wrapper
mkdir -p work other; git init -q work/r; git init -q other/r
git -C work/r remote add origin https://github.com/acme/x
eq "bob's folder gets bob's token"   "$(https_as work/r)"  "username=bob password=tokB "
eq "elsewhere gets alice's token"    "$(https_as other/r)" "username=alice password=tokA "
eq "the https remote is still https" "$(git -C work/r remote get-url origin)" https://github.com/acme/x
gh_other_host bob alice   # both are logged in to another host too, with other tokens
eq "the other host's token, asked for there"       "$(GH_HOST=ghe.example /usr/bin/gh auth token --user bob)" ghe-bob
eq "GH_HOST names it: git still gets bob's github.com token" "$(GH_HOST=ghe.example https_as work/r)" "username=bob password=tokB "
gh_accounts alice   # bob logs out of gh
raw() { printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 "$@" 2>/root/err | grep -E '^(username|password)=' | tr '\n' ' '; }
eq "bob logged out: git is handed nothing"         "$(raw git -C work/r credential fill)" ""
eq "bob logged out: one line says so"              "$(grep -c '^ndg: gh has no token for bob: no oauth token found for github.com account bob$' /root/err)" 1
eq "no gh anywhere: git is handed nothing"         "$(mv /usr/bin/gh /root/gh.away; raw /usr/bin/env PATH=/bin /usr/bin/git -C other/r credential fill)" ""
eq "no gh anywhere: one line says so"              "$(grep -c '^ndg: cannot find gh$' /root/err)" 1
mkdir -p /opt/homebrew/bin; mv /root/gh.away /opt/homebrew/bin/gh   # git run by Homebrew, whose PATH has no gh
eq "gh only in Homebrew's folder, not on PATH: git gets the token" "$(raw /usr/bin/env PATH=/usr/bin:/bin:/usr/sbin:/sbin git -C other/r credential fill)" "username=alice password=$(gh_tok alice) "
mkdir -p /srv/brew/bin; mv /opt/homebrew/bin/gh /srv/brew/bin/gh   # gh somewhere unusual, with ndg beside it
ln -s $NDG /srv/brew/bin/ndg; ln -sf /srv/brew/bin/ndg $G/ndg
eq "gh only beside ndg, in a folder nobody knows: git gets the token" "$(raw /usr/bin/env PATH=/usr/bin:/bin git -C other/r credential fill)" "username=alice password=$(gh_tok alice) "
mv /srv/brew/bin/gh /usr/bin/gh
: > .config/gh/hosts.yml; gh_other_host bob alice   # logged in to another host only, and no GH_HOST
eq "bob logged in to another host only: git is handed nothing" "$(raw git -C work/r credential fill)" ""
gh_accounts alice   # bob logged out of github.com again
# `gh api` needs GitHub: this stand-in answers it for envA (alice's) and envB (bob's), and passes the rest on.
# It refuses a call that would read the person's gh config or start their pager. A refused token gets a body on
# stdout, as from the real gh, here one that names Bob.
cat > fake/gh <<'X'
#!/bin/sh
[ "$1" = api ] || exec /usr/bin/gh "$@"
echo "$*" >> /root/api.log
[ "$*" = "api https://api.github.com/user -q .login" ] || exit 1
[ "${GH_CONFIG_DIR-}/${GH_PAGER-}/${GH_TELEMETRY-}" = /nonexistent//disabled ] || exit 1
case $GH_TOKEN in envA) echo alice ;; envB) echo Bob ;; *) echo Bob; exit 1 ;; esac
X
chmod +x fake/gh
export GH_PAGER=less
with() { GH_TOKEN=$1 raw git -C "$2" credential fill; }   # with TOKEN REPO
said() { grep '^ndg:' /root/err; }
no="ndg: gh has no token for bob: no oauth token found for github.com account bob; GH_TOKEN"
eq "bob logged out, GH_TOKEN is bob's: git gets it" "$(with envB work/r)" "username=bob password=envB "
eq "and nothing is said"                            "$(cat /root/err)" ""
eq "GH_TOKEN is alice's: git is handed nothing"     "$(with envA work/r)" ""
eq "one line says whose it is, with gh's reason"    "$(said)" "$no is alice's"
eq "GH_TOKEN GitHub refuses: git is handed nothing" "$(with envX work/r)" ""
eq "one line says it was not checked, and no token" "$(said)/$(grep -c envX /root/err)" "$no could not be checked with GitHub/0"
: > /root/api.log
eq "alice logged in: her stored token wins, GitHub is not asked" "$(with envA other/r)/$(cat /root/api.log)" "username=alice password=tokA /"
mv /usr/bin/gh /root/gh.away; rm fake/gh
eq "no gh, GH_TOKEN set: the one line says only that" "$(GH_TOKEN=envB $NDG credential bob get 2>&1)" "ndg: cannot find gh"
mv /root/gh.away /usr/bin/gh
printf '#!/bin/sh\necho "$*" >> /root/mine.log\necho username=mine\necho password=minetok\n' > /root/mine; chmod +x /root/mine
printf '[credential]\n\thelper = /root/mine\n' >> .gitconfig   # the person's own helper, after the include line
calls() { cat /root/mine.log 2>/dev/null | wc -l | tr -d ' '; }
eq "bob logged out: the person's own helper after the line answers" "$(https_as work/r)/calls $(calls)" "username=mine password=minetok /calls 1"
gh_accounts alice bob; : > /root/mine.log
eq "bob logged in: this helper answers, the person's is not called" "$(https_as work/r)/calls $(calls)" "username=bob password=tokB /calls 0"
done_spike
