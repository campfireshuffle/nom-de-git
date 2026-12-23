# CLAIM: the gh wrapper never writes ~/.gitconfig and prints nothing of its own. Every `gh auth` command
# passes through: gh's stdout, stderr and exit code come back untouched, and ~/.gitconfig holds exactly
# the bytes the real gh alone leaves.
# `gh auth login` and `gh auth refresh` need GitHub, so a stand-in answers for them here: it prints to
# stdout and stderr and exits 7.
# MUTANT: the wrapper prints a line of its own after gh auth.
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
layout alice 'folder:bob:~/work'
mkdir -p work; git init -q work/r; git -C work/r remote add origin https://github.com/acme/x
mkdir -p /root/real
cat > /root/real/gh <<'X'
#!/bin/sh
case "${1:-} ${2:-}" in "auth login"|"auth refresh") echo "out:$2"; echo "err:$2" >&2; exit 7 ;; esac
exec /usr/bin/gh "$@"
X
chmod +x /root/real/gh
PATH=$G/bin:/root/real:$PATH
mutant && export NDG_BREAK=auth-prints
state() { echo "$(stat -c %i .gitconfig) $(cksum < .gitconfig)"; }
eq "gh is the wrapper" "$(command -v gh)" $G/bin/gh
before=$(state)
gh auth status >/dev/null 2>&1; gh auth token >/dev/null 2>&1
out=$(gh auth login 2>/root/err); rc=$?
eq "gh auth login: exit code, stdout and stderr are gh's, untouched" "$rc/$out/$(cat /root/err)" "7/out:login/err:login"
out=$(gh auth refresh 2>/root/err); rc=$?
eq "gh auth refresh: the same"                   "$rc/$out/$(cat /root/err)" "7/out:refresh/err:refresh"
eq "status, token, login and refresh leave ~/.gitconfig the same file with the same bytes" "$(state)" "$before"
mkdir -p /root/h2/.config; cp .gitconfig /root/h2/; cp -r .config/gh /root/h2/.config/
HOME=/root/h2 /usr/bin/gh auth setup-git
out=$(gh auth setup-git 2>/root/err); rc=$?
eq "gh auth setup-git through the wrapper: succeeded, nothing printed" "$rc/$out/$(cat /root/err)" "0//"
eq "gh really did write its credential block" "$(git config --global --get-all credential.https://github.com.helper | grep -c 'auth git-credential')" 1
eq "~/.gitconfig holds exactly the bytes the real gh alone leaves: the wrapper wrote nothing" "$(cksum < .gitconfig)" "$(cksum < /root/h2/.gitconfig)"
done_spike
