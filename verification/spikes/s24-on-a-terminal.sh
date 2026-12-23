# CLAIM: on a terminal `ndg` prints one line when everything matches: the account, its login, the email and a
# green tick. When a row differs it prints the table, padded, the last column green or red, and then what to do,
# and doing exactly that puts it right. Piped, or with NO_COLOR set, it is always the plain table: no line, no
# colour, no advice. The exit code is the same either way.
# MUTANTS: 8
#   1 no advice   2 the table even when everything matches   3 the tick even when a row differs
#   4 advice in piped output   5 the include line is never missed
#   6 GIT_CONFIG_GLOBAL is not named   7 gh is taken to be in reach of every program
#   8 a helper from an older ndg passes for the one it makes now
. /spikes/lib.sh
NAME='Alice Example' account personal alice@home.example alice; NAME='Bob Example' account work bob@acme.example bob
gh_two_accounts
layout personal 'folder:work:~/work'
mut 1 && export NDG_BREAK=no-advice
mut 2 && export NDG_BREAK=always-table
mut 3 && export NDG_BREAK=always-ok
mut 4 && export NDG_BREAK=pipes-advice
mut 5 && export NDG_BREAK=assumes-https
mut 6 && export NDG_BREAK=ignores-GIT_CONFIG_GLOBAL
mut 7 && export NDG_BREAK=assumes-gh
mut 8 && export NDG_BREAK=assumes-current
OLD=$PATH; PATH=$G/bin:$PATH; export SHELL=/bin/zsh
mkdir -p work plain; git init -q work/r; cd work/r
E=$(printf '\033')
see() { /built/pty $NDG | tr -d '\r'; }                          # what a person sees
says() { see | sed "s/$E\[[0-9]*m//g" | grep -c -F -- "$1"; }     # is that line there
code() { /built/pty $NDG >/dev/null; echo $?; }
ok() { eq "$1" "$(see)/exit $(code)" "work: bob, bob@acme.example  $E[32m✓$E[0m/exit 0"; }
ok "everything matches: one line, exit 0"
eq "outside a repo: the account and its login"  "$(cd /root/plain && see)" "personal: alice  $E[32m✓$E[0m"
eq "piped: the table"                           "$($NDG | wc -l | tr -d ' ')" 7
eq "NO_COLOR set, on a terminal: the plain table" "$(NO_COLOR=1 see)" "$($NDG)"
# each problem: the table and the way out, and taking it works
git config user.email old@personal.example
eq "an email set in the repo: a red actual, padded, exit 1" "$(see | grep "^email" | sed 's/  */ /g')/exit $(code)" "email bob@acme.example $E[31mold@personal.example$E[0m/exit 1"
eq "and the matching rows are green"            "$(see | grep "^name" | grep -c "$E\[32mBob Example$E\[0m")" 1
eq "it says what to run"                        "$(says 'git config --unset user.email')" 1
eq "piped: no advice, no colour"                "$($NDG | grep -c -e unset -e "$E")/$($NDG | wc -l | tr -d ' ')" 0/7
git config --unset user.email; ok "that puts it right"
cp /root/.gitconfig /root/keep; : > /root/.gitconfig
eq "no include line: the lines to add"          "$(says '[include]')/$(says 'path = ~/.config/nom-de-git/gitconfig')/exit $(code)" 1/1/exit\ 1
see | sed "s/$E\[[0-9]*m//g" | grep -A1 -F '[include]' >> /root/.gitconfig; ok "pasting them puts it right"
/usr/bin/gh auth setup-git
eq "gh's lines below ours: move the include line" "$(says 'to the very end of ~/.gitconfig')/$(says '[include]')" 1/1
cp /root/keep /root/.gitconfig
PATH=$OLD; eq "gh is not ours: the PATH line, for this shell" "$(says 'at the end of ~/.zshrc')/$(says 'export PATH="$HOME/.config/nom-de-git/bin:$PATH"')" 1/1
eq "in fish: fish's own"                        "$(SHELL=/usr/bin/fish says 'fish_add_path --path --move ~/.config/nom-de-git/bin')" 1
eval "$(see | sed "s/$E\[[0-9]*m//g" | grep '^  export PATH')"; ok "running it puts it right"
sed -i 's/bob@acme.example/bob@new.example/' $G/config.toml
eq "the config was edited: run ndg apply, and nothing else" "$(says '  ndg apply')/$(says 'See https')" 1/0
ndg apply; eq "that puts it right"              "$(see | cut -d' ' -f1-3)" "work: bob, bob@new.example"
sed -i "s|^  helper = .*credential bob\"|  helper = \"!f() { gh auth token --user bob; }; f\"|" $G/work.gitconfig   # as an older ndg made it
eq "ndg was upgraded: a red https row, and run ndg apply" "$($NDG | grep ^https | cut -f3)/$(says '  ndg apply')/exit $(code)" "outdated/1/exit 1"
ndg apply; eq "that puts it right"              "$(code)" 0
K=/root/.ssh/nom-de-git-work; rm $K.pub
eq "the .pub is missing: how to make it"        "$(says "ssh-keygen -y -f $K > $K.pub")" 1
eval "$(see | sed "s/$E\[[0-9]*m//g" | grep '^  ssh-keygen')"; eq "that puts it right" "$(code)" 0
eq "GH_TOKEN set"                               "$(GH_TOKEN=x says 'GH_TOKEN or GITHUB_TOKEN is set')" 1
eq "GIT_SSH_COMMAND set"                        "$(GIT_SSH_COMMAND='ssh -v' says 'GIT_SSH_COMMAND is set')" 1
# a tool that brings its own global git config
printf '[user]\n  name = Tool\n' > /root/tool.gitconfig; export GIT_CONFIG_GLOBAL=/root/tool.gitconfig
eq "GIT_CONFIG_GLOBAL set: it is named, with its file" "$(says 'so git reads /root/tool.gitconfig, not ~/.gitconfig')/$(says 'at the very end of ~/.gitconfig')" 1/0
see | sed "s/$E\[[0-9]*m//g" | grep -A1 -F '[include]' >> /root/tool.gitconfig; eq "pasting the lines there puts it right" "$(code)" 0
unset GIT_CONFIG_GLOBAL
# gh where only this shell looks
mkdir -p /srv/odd; mv /usr/bin/gh /srv/odd/gh; PATH=$PATH:/srv/odd
eq "gh out of reach of other programs: a red https row and the link to make" "$($NDG | grep ^https | cut -f3)/$(says 'sudo ln -s /srv/odd/gh /usr/local/bin/gh')" "no gh/1"
mkdir -p /usr/local/bin; ln -s /srv/odd/gh /usr/local/bin/gh; eq "making it puts it right" "$(code)" 0
rm /usr/local/bin/gh /srv/odd/gh; eq "no gh at all: said once" "$(says "gh isn't installed")" 1
mv $G/config.toml /root/c; eq "no config yet: where to start" "$(says '#quick-start')/exit $(code)" 1/exit\ 2
done_spike
