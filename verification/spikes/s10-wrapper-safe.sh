# CLAIM: the gh wrapper (ndg reached as gh) is safe to put first on PATH:
#  (a) reached as `gh`, directly or through a symlink, with both on PATH, it finds the real gh and never calls itself;
#  (b) when the place's account has no token in gh's store, it exits non-zero with one line and does not
#      run the real gh for the command (the only real-gh call is the token lookup);
#  (c) a GH_TOKEN (or GITHUB_TOKEN) already in the environment is left alone, as the real gh would use it;
#  (d) `gh auth ...` passes through with no GH_TOKEN added.
# MUTANT: the wrapper compares names, not files, when looking for the real gh, and calls itself.
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
layout alice 'folder:bob:~/work/'
gh_logged                                   # /root/real/gh: logs, then runs /usr/bin/gh
gh_wrapper /root/bin                        # the wrapper itself, as /root/bin/gh
mkdir -p sym; ln -s /root/bin/gh sym/gh     # and a symlink to it, earlier on PATH
mutant && export NDG_BREAK=compare-names
PATH=/root/sym:/root/bin:$PATH
mkdir -p work other; git init -q work/r; git init -q other/r
cd /root/work/r
eq "(a) gh is the symlink"   "$(command -v gh)" /root/sym/gh
timeout 5 gh config get git_protocol >/dev/null 2>&1
eq "(a) through the symlink: returns, no self-call"   "$?" 0
eq "(a) through the symlink: real gh ran as bob"      "$(gh_saw)" "config get git_protocol|GH_TOKEN=tokB"
timeout 5 /root/bin/gh config get editor >/dev/null 2>&1
eq "(a) reached directly: real gh ran as bob"         "$(gh_saw)" "config get editor|GH_TOKEN=tokB"
eq "(c) real gh: GH_TOKEN beats the stored account"   "$(GH_TOKEN=zzz /usr/bin/gh auth token)" zzz
eq "(c) real gh: GITHUB_TOKEN does too"               "$(GITHUB_TOKEN=yyy /usr/bin/gh auth token)" yyy
GH_TOKEN=zzz timeout 5 gh config get pager >/dev/null 2>&1
eq "(c) wrapper leaves an existing GH_TOKEN alone"    "$(gh_saw)" "config get pager|GH_TOKEN=zzz"
GITHUB_TOKEN=yyy timeout 5 gh config get prompt >/dev/null 2>&1
eq "(c) wrapper adds no GH_TOKEN over a GITHUB_TOKEN" "$(gh_saw)" "config get prompt|GH_TOKEN=unset"
eq "(d) gh auth token passes through: gh's active account" "$(timeout 5 gh auth token)" tokA
eq "(d) gh auth ...: no GH_TOKEN added"               "$(gh_saw)" "auth token|GH_TOKEN=unset"
gh_accounts alice                            # (b) bob logs out of gh; the folder still picks bob
eq "(b) real gh: no token for an account not in its store" "$(/usr/bin/gh auth token --user bob 2>/dev/null; echo $?)" 1
: > /root/gh.log
msg=$(timeout 5 gh config get http_unix_socket 2>&1 >/dev/null); rc=$?
eq "(b) wrapper exits non-zero, with one line"  "$rc/$msg" "1/ndg: gh has no token for bob: no oauth token found for github.com account bob"
eq "(b) the command never reached the real gh"  "$(cat /root/gh.log)" "auth token --hostname github.com --user bob|GH_TOKEN=unset"
done_spike
