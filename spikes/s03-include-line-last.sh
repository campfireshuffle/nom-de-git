# CLAIM: in ~/.gitconfig the last value wins. A value set before the person's include line loses to the
# account; a value set after it silently wins. So the line must be the last thing in ~/.gitconfig. The
# person's other settings are kept either way.
# MUTANT: the line is put first, before the person's own settings.
. /spikes/lib.sh
account alice me@home; account bob me@work
OWN='[user]
  email = old@global
[alias]
  st = status
'
if mutant; then layout alice 'folder:bob:~/work'; printf '%s' "$OWN" >> .gitconfig; else PRE=$OWN layout alice 'folder:bob:~/work'; fi
git init -q plain; mkdir -p work
eq "a value set before the line loses to the account" "$(git -C plain config user.email)" me@home
eq "the person's other settings are kept"             "$(git -C plain config alias.st)" status
printf '[user]\n  email = stray@late\n' >> .gitconfig
git init -q work/q
eq "a value set after the line silently wins"         "$(git -C work/q config user.email)" stray@late
done_spike
