# CLAIM: the account file exactly as `ndg apply` generates it works with nothing standing in for
# it: its sshCommand line is what git runs for clone, fetch and push in that account's folder, and a
# commit made there verifies against that account's signing key and not another's. Every account file
# sets the same full set of keys, so no value of the default account shows through in another account's
# repo. `ssh_command` replaces the transport command and nothing else: that account still signs with
# ~/.ssh/nom-de-git-<label>.pub, and a commit there verifies against that key and no other account's. `key`
# names the key file for pushing and for signing, also when its path has a space. Without `key` the file is
# named after the label, so after a label is renamed and apply run, the account looks for the new name.
# `ssh` is a logging stand-in first on PATH (lib.sh); it serves the repos in /root/srv so the clone, fetch
# and push really finish. s08 shows what the real ssh makes of the generated file.
# MUTANTS: 4
#   1 bob's file lacks its sshCommand   2 `key` is not used for signing   3 `ssh_command` is not used
#   4 an account with `ssh_command` signs with another account's key
. /spikes/lib.sh
account alice me@home; account bob me@work
SSH_COMMAND='corp-ssh --team x' account carol me@side
mkdir -p 'My Keys'; ssh-keygen -q -t ed25519 -N '' -f '/root/My Keys/id work'
KEY='~/My Keys/id work' account dana me@four
mut 2 && export NDG_BREAK=sign-default
mut 4 && export NDG_BREAK=sign-other
layout alice 'folder:bob:~/work' 'folder:carol:~/side' 'folder:dana:~/four'
mut 1 && sed -i '/sshCommand/d' $G/bob.gitconfig   # then alice's line, read first, is the one left
mut 3 && sed -i 's|sshCommand = .*|sshCommand = ssh -F /root/.config/nom-de-git/alice.ssh_config|' $G/carol.gitconfig
printf '#!/bin/sh\necho "corp $*" >> /root/ssh.log\nexit 1\n' > /root/fake/corp-ssh; chmod +x /root/fake/corp-ssh
eq "bob's file has the line"         "$(git config -f $G/bob.gitconfig core.sshCommand)" "ssh -F /root/.config/nom-de-git/bob.ssh_config"
eq "ssh on PATH is the stand-in"     "$(command -v ssh)" /root/fake/ssh
mkdir -p srv/acme srv/zed work side four; git init -q --bare srv/acme/x.git; git init -q --bare srv/zed/y.git
B="-F /root/.config/nom-de-git/bob.ssh_config"; A="-F /root/.config/nom-de-git/alice.ssh_config"
(cd work && git clone -q git@github.com:acme/x.git c 2>/dev/null)
eq "clone runs ssh with bob's settings"  "$(ssh_line)" "$B -o SendEnv=GIT_PROTOCOL git@github.com git-upload-pack 'acme/x.git'"
eq "the clone finished"                  "$(git -C work/c config remote.origin.url)" git@github.com:acme/x.git
git -C work/c commit -q --allow-empty -m x
git -C work/c push -q origin HEAD 2>/dev/null
eq "push runs ssh with bob's settings"   "$(ssh_line)" "$B git@github.com git-receive-pack 'acme/x.git'"
eq "the push arrived, authored as bob"   "$(git -C srv/acme/x.git log -1 --format=%ae --all)" me@work
git -C work/c fetch -q 2>/dev/null
eq "fetch runs ssh with bob's settings"  "$(ssh_line)" "$B -o SendEnv=GIT_PROTOCOL git@github.com git-upload-pack 'acme/x.git'"
git clone -q git@github.com:zed/y.git d 2>/dev/null
eq "a clone outside every folder uses the default's settings" "$(ssh_line)" "$A -o SendEnv=GIT_PROTOCOL git@github.com git-upload-pack 'zed/y.git'"
echo "me@work $(cat .ssh/nom-de-git-bob.pub)" > signers-bob; echo "me@work $(cat .ssh/nom-de-git-alice.pub)" > signers-alice
git -C work/c -c gpg.ssh.allowedSignersFile=/root/signers-bob verify-commit HEAD >/dev/null 2>&1
eq "the commit verifies against bob's key"          "$?" 0
git -C work/c -c gpg.ssh.allowedSignersFile=/root/signers-alice verify-commit HEAD >/dev/null 2>&1
eq "the commit does not verify against alice's key" "$?" 1
eq "every account key in effect comes from bob's file" "$(not_from work/c bob)" ""
eq "the helper list is reset just before bob's helper" "$(git -C work/c config --get-all credential.https://github.com.helper | tail -2 | head -1)" ""
git init -q side/r; git -C side/r remote add origin git@github.com:acme/s.git; git -C side/r fetch -q 2>/dev/null
eq "ssh_command: fetch runs it, not ssh"            "$(ssh_line | cut -d' ' -f1-3)" "corp --team x"
eq "nothing of carol's comes from another file"     "$(not_from side/r carol)" ""
eq "ssh_command: carol signs with the key named after her label" "$(git -C side/r config user.signingkey)" /root/.ssh/nom-de-git-carol.pub
git -C side/r commit -q --allow-empty -m x
echo "me@side $(cat .ssh/nom-de-git-carol.pub)" > signers-carol; echo "me@side $(cat .ssh/nom-de-git-alice.pub)" > signers-alice-as-carol
git -C side/r -c gpg.ssh.allowedSignersFile=/root/signers-carol verify-commit HEAD >/dev/null 2>&1
eq "ssh_command: the commit verifies against carol's key"          "$?" 0
git -C side/r -c gpg.ssh.allowedSignersFile=/root/signers-alice-as-carol verify-commit HEAD >/dev/null 2>&1
eq "ssh_command: and not against the default account's key"       "$?" 1
git init -q four/r; git -C four/r remote add origin git@github.com:acme/f.git; git -C four/r fetch -q 2>/dev/null
eq "key with a space in its path: git runs ssh with dana's settings" "$(used_ssh)" dana
eq "the real ssh reads that path whole"             "$(real_ssh -F $G/dana.ssh_config git@github.com)" "identitiesonly yes identityfile /root/My Keys/id work "
git -C four/r commit -q --allow-empty -m x
echo "me@four $(cat '/root/My Keys/id work.pub')" > signers-dana
git -C four/r -c gpg.ssh.allowedSignersFile=/root/signers-dana verify-commit HEAD >/dev/null 2>&1
eq "key: the commit is signed with that key"        "$?" 0
# a label renamed: [bob] becomes [robert], apply is run, the person has made no key under the new name yet
sed -i 's/^\[bob\]$/[robert]/' $G/config.toml; ndg apply
eq "renamed label: the old account file is gone"         "$(ls $G | grep -c '^bob\.')" 0
eq "renamed label: git is told to sign with the new name's key" "$(git -C work/c config user.signingkey)" /root/.ssh/nom-de-git-robert.pub
eq "renamed label: and to offer it to github.com"        "$(real_ssh -F $G/robert.ssh_config git@github.com)" "identitiesonly yes identityfile /root/.ssh/nom-de-git-robert "
eq "renamed label: the report's signing row expects that file and finds none" "$(cd work/c && ndg 2>/dev/null | awk -F'\t' '$1 == "signing" { print $2 "/" $3 }')" /root/.ssh/nom-de-git-robert.pub/none
done_spike
