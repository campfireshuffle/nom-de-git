# CLAIM: `ndg apply` writes nom-de-git's own files and nothing else: gitconfig, places, one
# <label>.gitconfig per account, one <label>.ssh_config per account without ssh_command, and
# two links to ndg: bin/gh and ndg.
# It prints nothing and exits 0. A second run changes no byte and replaces no file. After the config is
# edited the report shows the difference until apply runs again. An account taken out of the config has its
# files removed; a file the person put there stays. A refused config changes nothing, also on the very first run. apply never touches
# ~/.gitconfig, config.toml, ~/.ssh or gh's store: it makes no key and does not switch gh's account.
# MUTANTS: 4
#   1 apply rewrites its files on every run   2 apply does not check the config   3 apply prints on success
#   4 apply removes any *.gitconfig that is no account's, whoever made it
. /spikes/lib.sh
mut 1 && export NDG_BREAK=always-write
mut 3 && export NDG_BREAK=apply-prints
mut 4 && export NDG_BREAK=removes-any
NAME='Alice Example' account personal alice@home.example alice; NAME='Bob Example' account work bob@acme.example bob
NOKEY=1 SSH_COMMAND=/usr/local/bin/corp-ssh account client carol@client.example carol
gh_accounts alice bob carol
mkdir -p work cl; git init -q work/r
printf '[user]\n  name = Mine\n' > /root/.gitconfig
own() { cksum /root/.gitconfig /root/.config/gh/* /root/.ssh/* 2>/dev/null; }
gen() { (cd $G && find . -type f ! -name config.toml -exec cksum {} + | sort); }
ino() { (cd $G && find . ! -name config.toml -exec stat -c '%n %i %Y' {} + | sort); }
# first run with a refused config: nothing is made
mut 2 && export NDG_BREAK=no-checks
printf 'default = "nobody"\n\n[personal]\ngithub = "alice"\nname = "A"\nemail = "a@x"\n' > $G/config.toml
out=$(ndg apply 2>/root/err); rc=$?
eq "a refused first run: exit 2, nothing on stdout, one line on stderr" "$rc/$out/$(cat /root/err)" "2//ndg: config.toml line 1: default names no block: nobody"
eq "and nothing was made" "$(ls -A $G)" config.toml
OWN=$(own)
out=$(generate personal 'work|~/work' 'client|~/cl' 'personal|' 2>&1); rc=$?
CONF=$(cksum < $G/config.toml)
eq "apply: exit 0 and prints nothing" "$rc/$out" "0/"
eq "exactly these files" "$(cd $G && find . ! -type d | sort | tr '\n' ' ')" "./bin/gh ./client.gitconfig ./config.toml ./gitconfig ./ndg ./personal.gitconfig ./personal.ssh_config ./places ./work.gitconfig ./work.ssh_config "
eq "no temporary folder is left" "$(ls -A $G | grep -c '^\.')" 0
eq "~/.gitconfig, ~/.ssh and gh's store untouched; no key made for client" "$(own)/$(ls /root/.ssh | grep -c client)" "$OWN/0"
eq "gh's active account is still alice" "$(cd / && /usr/bin/gh auth status --active 2>&1 | sed -n 's/.* account \([^ ]*\).*/\1/p')" alice
eq "config.toml untouched" "$(cksum < $G/config.toml)" "$CONF"
PRE='[user]
  name = Mine
' person_adds_line; OWN=$(own)
PATH=$G/bin:$PATH
eq "the report is clean" "$(cd work/r && ndg >/dev/null 2>&1; echo $?)" 0
B1=$(gen); I1=$(ino); sleep 1
out=$(ndg apply 2>&1); rc=$?
eq "second run: exit 0, prints nothing" "$rc/$out" "0/"
eq "second run: no byte changed"        "$(gen)" "$B1"
eq "second run: no file replaced or touched" "$(ino)" "$I1"
sed -i 's/bob@acme.example/bob@new.example/' $G/config.toml
eq "config edited: the report shows it, exit 1" "$(cd work/r; ndg | awk -F'\t' 'NR>1 && $2!=$3 { print $1 ":" $2 ":" $3 }'; ndg >/dev/null; echo $?)" "email:bob@new.example:bob@acme.example
1"
ndg apply
eq "after apply the report is clean and git has the new value" "$(cd work/r && ndg >/dev/null; echo $?)/$(git -C work/r config user.email)" 0/bob@new.example
# a refused config leaves the earlier files as they were
B2=$(gen); I2=$(ino); cp $G/config.toml /root/good.toml
printf '\n[work]\ngithub = "x"\nname = "x"\nemail = "x@x"\n' >> $G/config.toml
out=$(ndg apply 2>/root/err); rc=$?
eq "a refused config: exit 2, nothing on stdout" "$rc/$out" "2/"
eq "its one line on stderr" "$(sed 's/line [0-9]*/line N/' /root/err)" "ndg: config.toml line N: two blocks are called [work]"
eq "the earlier files are byte-identical and not replaced" "$(gen)/$(ino)" "$B2/$I2"
cp /root/good.toml $G/config.toml
# an account taken out of the config, next to a file of the person's own
printf '[user]\n' > $G/mine.gitconfig
generate personal 'work|~/work' 'personal|'
eq "client's file is removed with its block" "$(cd $G && ls | grep -v '^mine' | tr '\n' ' ')" "bin config.toml gitconfig ndg personal.gitconfig personal.ssh_config places work.gitconfig work.ssh_config "
eq "a file the person put there stays"        "$(cat $G/mine.gitconfig 2>&1)" "[user]"
B3=$(ino); ndg apply; eq "and does not make apply write again"      "$(ino)" "$B3"
eq "and its folder falls to the default"     "$(git init -q cl/r; git -C cl/r config user.email)" alice@home.example
eq "through all of it ~/.gitconfig, ~/.ssh and gh's store untouched" "$(own)" "$OWN"
done_spike
