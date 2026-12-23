# CLAIM: two blocks may name the same `github` login: one GitHub account, a different name or email per
# folder (a work email in ~/work). Each folder gets its block's name and email, both use the same token,
# and the reports are clean.
# MUTANT: the old refusal of one login under two blocks is back.
. /spikes/lib.sh
mutant && export NDG_BREAK=one-login
NAME='Alice Example' account personal alice@home.example alice
NAME='Alice at Acme' account work alice@acme.example alice
gh_accounts alice
mkdir -p work plain; git init -q work/r; git init -q plain/r
layout personal 'folder:work:~/work' 2>/root/err; rc=$?
gh_logged; PATH=$G/bin:$PATH
eq "the config is accepted" "$rc/$(cat /root/err)" 0/
eq "~/work: the work block's name and email" "$(git -C work/r config user.name) <$(git -C work/r config user.email)>" "Alice at Acme <alice@acme.example>"
eq "elsewhere: the personal block's"         "$(git -C plain/r config user.name) <$(git -C plain/r config user.email)>" "Alice Example <alice@home.example>"
eq "one login, one token, for gh in both"    "$(as work/r repo list)/$(as plain/r repo list)" tokA/tokA
eq "and for https in both"                   "$(https_as work/r)/$(https_as plain/r)" "username=alice password=tokA /username=alice password=tokA "
eq "each folder signs with its own block's key" "$(git -C work/r config user.signingkey)/$(git -C plain/r config user.signingkey)" "/root/.ssh/nom-de-git-work.pub//root/.ssh/nom-de-git-personal.pub"
eq "both reports are clean"                  "$(cd work/r && ndg >/dev/null 2>&1; echo $?)/$(cd plain/r && ndg >/dev/null 2>&1; echo $?)" 0/0
eq "the report names the label and its folder" "$(cd work/r && ndg 2>/dev/null | head -1)" "account${TAB}work${TAB}/root/work"
done_spike
