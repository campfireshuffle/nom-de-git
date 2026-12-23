# CLAIM: for https remotes, the credential helper in each generated account file hands git that account's
# token. https is not rewritten to ssh. The helper asks `gh` by name, which on the shipped layout is
# nom-de-git's wrapper, first on PATH; the wrapper passes `gh auth token` straight to the real gh. The
# reset line `helper =` comes first. When the account has no token, or gh cannot be found, the helper
# hands git nothing at all (never a username with an empty password) and says so on stderr. It asks for the
# github.com token by name: a GH_HOST naming another host, where the account has another token, changes nothing,
# and an account logged in to another host only gets nothing. A helper of the person's own, read after the
# include line, is not called when this helper answers, and is called when it hands git nothing.
# MUTANTS: 5   (1: no reset line; 2: a helper that answers with a username and an empty password;
#               3: a helper that does not name github.com, so GH_HOST or gh's default host picks the host;
#               4: a helper that answers with no username, so git asks the next helper;
#               5: a helper that tells git to stop when it has no token, so the person's helper is never asked)
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
layout alice 'folder:bob:~/work/'
mut 1 && sed -i '/^  helper =$/d' $G/alice.gitconfig $G/bob.gitconfig
mut 2 && for a in alice bob; do
  cat > /root/h <<X
  helper = "!f() { test \"\$1\" = get && echo username=$a && echo password=\$(gh auth token --user $a 2>/dev/null); }; f"
X
  awk 'FNR==NR{h=$0;next} /helper = "!f/{print h;next} {print}' /root/h $G/$a.gitconfig > /root/t && mv /root/t $G/$a.gitconfig
done
mut 3 && sed -i 's/ --hostname github.com//' $G/alice.gitconfig $G/bob.gitconfig
mut 4 && sed -i 's/echo username=[a-z]*; //' $G/alice.gitconfig $G/bob.gitconfig
mut 5 && sed -i "s/|| echo 'ndg:/|| echo quit=1; echo 'ndg:/" $G/alice.gitconfig $G/bob.gitconfig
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
eq "bob logged out: one line says so"              "$(grep -c '^ndg: gh has no token for bob; see gh auth status$' /root/err)" 1
eq "gh not on PATH: git is handed nothing"         "$(raw /usr/bin/env PATH=/bin /usr/bin/git -C other/r credential fill)" ""
eq "gh not on PATH: one line says so"              "$(grep -c '^ndg: gh has no token for alice; see gh auth status$' /root/err)" 1
: > .config/gh/hosts.yml; gh_other_host bob alice   # logged in to another host only, and no GH_HOST
eq "bob logged in to another host only: git is handed nothing" "$(raw git -C work/r credential fill)" ""
gh_accounts alice   # bob logged out of github.com again
printf '#!/bin/sh\necho "$*" >> /root/mine.log\necho username=mine\necho password=minetok\n' > /root/mine; chmod +x /root/mine
printf '[credential]\n\thelper = /root/mine\n' >> .gitconfig   # the person's own helper, after the include line
calls() { cat /root/mine.log 2>/dev/null | wc -l | tr -d ' '; }
eq "bob logged out: the person's own helper after the line answers" "$(https_as work/r)/calls $(calls)" "username=mine password=minetok /calls 1"
gh_accounts alice bob; : > /root/mine.log
eq "bob logged in: this helper answers, the person's is not called" "$(https_as work/r)/calls $(calls)" "username=bob password=tokB /calls 0"
done_spike
