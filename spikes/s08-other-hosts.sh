# CLAIM: a repo whose remote is not on github.com gets its folder's account (name, email, signing) like
# any other repo, and its SSH is exactly as it was before nom-de-git. The account's sshCommand points ssh at
# a generated file that names the account's key for github.com (and ssh.github.com) only and then reads
# the person's own ~/.ssh/config, so gitlab.com, a self-hosted server and a host alias get from the real
# ssh exactly the keys stock ssh would offer. On github.com the account's key is offered first.
# A connection the person's config shares (ControlMaster) is never shared on github.com: its socket is named for
# the host, not the account, so one account's push would go out on the other's connection.
# MUTANTS: 2
#   1 the line `ssh -i <key> -o IdentitiesOnly=yes`, which hands every host the account's key only
#   2 the generated file leaves the person's shared connections on for github.com
. /spikes/lib.sh
mut 2 && export NDG_BREAK=shares-connections
account alice me@home; account bob me@work
layout alice 'folder:bob:~/work'
mut 1 && sed -i 's|^  sshCommand = .*|  sshCommand = ssh -i /root/.ssh/nom-de-git-alice -o IdentitiesOnly=yes|' $G/alice.gitconfig
printf 'Host github-work\n  HostName github.com\n  IdentityFile ~/.ssh/id_work\nHost github.com\n  IdentityFile ~/.ssh/old\n' > .ssh/config
opts() { ssh_line | sed 's/ -o SendEnv=GIT_PROTOCOL.*//; s/ git@.*//'; }   # the options git handed ssh for the last fetch
try() { git init -q "$1"; git -C "$1" remote add origin "$2"; git -C "$1" fetch -q 2>/dev/null; }
mkdir -p work
try lab git@gitlab.com:me/x.git
eq "gitlab repo: the folder's account (here the default), signed" "$(git -C lab config user.email)/$(git -C lab config commit.gpgsign)/$(git -C lab config user.signingkey)" "me@home/true//root/.ssh/nom-de-git-alice.pub"
eq "gitlab.com: the real ssh offers what stock ssh offers" "$(real_ssh $(opts) git@gitlab.com)" "$(real_ssh git@gitlab.com)"
try ali git@github-work:acme/x.git
eq "host alias: the real ssh offers what stock ssh offers, the alias's own key" "$(real_ssh $(opts) git@github-work)" "$(real_ssh git@github-work)"
eq "host alias: that is the key from ~/.ssh/config"      "$(real_ssh git@github-work)" "identitiesonly no identityfile ~/.ssh/id_work "
try hub git@github.com:zed/x.git
eq "github.com: the account's key first, then the person's own" "$(real_ssh $(opts) git@github.com)" "identitiesonly yes identityfile /root/.ssh/nom-de-git-alice identityfile ~/.ssh/old "
try work/wk git@github.com:acme/x.git
eq "github.com, in bob's folder: bob's key first"        "$(real_ssh $(opts) git@github.com)" "identitiesonly yes identityfile /root/.ssh/nom-de-git-bob identityfile ~/.ssh/old "
eq "ssh.github.com on port 443 gets the key too"         "$(real_ssh $(opts) -p 443 git@ssh.github.com | cut -d' ' -f1-4)" "identitiesonly yes identityfile /root/.ssh/nom-de-git-bob"
try work/lab2 git@gitlab.com:team/y.git
eq "gitlab repo in bob's folder: bob's identity, ssh still stock" "$(git -C work/lab2 config user.email)/$([ "$(real_ssh $(opts) git@gitlab.com)" = "$(real_ssh git@gitlab.com)" ] && echo stock)" me@work/stock
printf 'Host *\n  ControlMaster auto\n  ControlPath ~/.ssh/cm-%%C\n  ControlPersist 60\n' >> .ssh/config
sock() { /usr/bin/ssh -G -F $G/$1.ssh_config "$2" | awk '$1 == "controlpath" { print $2 }'; }
eq "github.com: no shared connection, for either account" "$(sock alice git@github.com)/$(sock bob git@github.com)" "/"
eq "nor for ssh.github.com"                               "$(sock bob git@ssh.github.com)" ""
eq "the person's config does share connections"          "$(/usr/bin/ssh -G git@gitlab.com | grep -c '^controlpath .*/cm-')" 1
eq "gitlab.com: the person's shared connection stays"     "$(sock bob git@gitlab.com)" "$(/usr/bin/ssh -G git@gitlab.com | awk '$1 == "controlpath" { print $2 }')"
done_spike
