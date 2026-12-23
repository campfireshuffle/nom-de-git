# CLAIM (why the line goes in ~/.gitconfig): git also reads ~/.config/git/config, with no line added to
# ~/.gitconfig, but any key ~/.gitconfig sets wins over it, silently.
# Here the include line is put in ~/.config/git/config instead of ~/.gitconfig.
. /spikes/lib.sh
account alice me@home; account bob me@work
ENTRY=/root/.config/git/config layout alice 'folder:bob:~/work/'
mkdir -p work; git init -q work/r
eq "~/.gitconfig is untouched (empty)" "$(cat .gitconfig)" ""
eq "the rule in the XDG file applies"  "$(git -C work/r config user.email)" me@work
mutant || printf '[user]\n  email = old@global\n' > .gitconfig
eq "a user.email already in ~/.gitconfig beats it"      "$(git -C work/r config user.email)" old@global
eq "keys ~/.gitconfig does not set still come through"  "$(git -C work/r config user.signingkey)" /root/.ssh/nom-de-git-bob.pub
done_spike
