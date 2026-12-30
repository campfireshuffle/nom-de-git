# CLAIM: these are ALL the messages nom-de-git can print, each one line on stderr starting `ndg: `
# with no full stop, and nothing is ever printed otherwise:
#   a refused config, from either command (exit 2):   ndg: config.toml line N: REASON
#                                                      ndg: no config at PATH
#   apply cannot write its own folder (exit 1):        ndg: cannot write in PATH
#   config.toml (either command, exit 2), the generated list `places` (the report, exit 2; the wrapper,
#   exit 1, running nothing) or any generated file apply reads back (apply, exit 2, changing nothing)
#   cannot be read:                                    ndg: cannot read PATH
#     and then that line is the only output: no table, no error text of another tool, no `not logged in`
#   the wrapper, and the https helper, when the place's account has no token in gh's store (the wrapper exits 1):
#                                                      ndg: gh has no token for LOGIN: gh's own reason
#     from the helper, with a GH_TOKEN it cannot use, the same line goes on [s07]:
#                                                      ; GH_TOKEN is OTHER's
#                                                      ; GH_TOKEN could not be checked with GitHub
#   the wrapper (exit 127) and the https helper, when there is no gh: ndg: cannot find gh
# A clean report, apply, wrapped gh command and https request print nothing on stderr.
# MUTANT: apply lets the system's own error text through.
. /spikes/lib.sh
mutant && export NDG_BREAK=raw-errors
account home me@home alice; account work me@work bob
gh_two_accounts
layout home 'folder:work:~/work'; gh_logged; PATH=$G/bin:$PATH
mkdir -p work; git init -q work/r; git -C work/r remote add origin https://github.com/acme/x
err() { "$@" 2>&1 >/dev/null; }
eq "clean: report, apply, a wrapped gh command, an https request: nothing on stderr" \
   "$(cd work/r && err ndg)$(err ndg apply)$(cd work/r && err gh config get git_protocol)$(printf 'protocol=https\nhost=github.com\n\n' | err git -C work/r credential fill)" ""
cp /root/.config/nom-de-git/config.toml /root/good.toml
printf 'color = "x"\n' >> /root/.config/nom-de-git/config.toml
eq "refused config, apply"  "$(err ndg apply; ndg apply >/dev/null 2>&1; echo $?)" "ndg: config.toml line 13: unknown key color in [work]
2"
eq "refused config, report" "$(cd work/r && err ndg)" "ndg: config.toml line 13: unknown key color in [work]"
mv /root/.config/nom-de-git/config.toml /root/c.toml
eq "no config"              "$(err ndg)" "ndg: no config at /root/.config/nom-de-git/config.toml"
cp /root/good.toml /root/.config/nom-de-git/config.toml
gh_accounts alice
eq "wrapper, account logged out: one line, exit 1" "$(cd work/r && err gh repo list; cd /root/work/r && gh repo list >/dev/null 2>&1; echo $?)" "ndg: gh has no token for bob: no oauth token found for github.com account bob
1"
eq "https helper, account logged out: the same line" "$(printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 git -C work/r credential fill 2>&1 >/dev/null | grep '^ndg:')" "ndg: gh has no token for bob: no oauth token found for github.com account bob"
gh_two_accounts
# apply cannot write: its bin is a file, so making the folder fails (root ignores permissions, so this is how)
mv /root/.config/nom-de-git/bin /root/bin.away; : > /root/.config/nom-de-git/bin
sed -i 's/me@work/me@new/' /root/.config/nom-de-git/config.toml
eq "apply cannot write: one line, exit 1" "$(err ndg apply; ndg apply >/dev/null 2>&1; echo $?)" "ndg: cannot write in /root/.config/nom-de-git
1"
mv /root/.config/nom-de-git/bin /root/bin.file; mv /root/bin.away /root/.config/nom-de-git/bin; ndg apply
# a file nom-de-git reads cannot be read. Root reads anything, so these run as an ordinary user who owns the home folder.
adduser -D u 2>/dev/null; chown -R u /root
asu() { su u -c "cd /root/work/r && HOME=/root PATH=$PATH $*" 2>&1; echo "exit $?"; }   # everything it prints, then its exit code
CR="ndg: cannot read /root/.config/nom-de-git"
chmod 000 /root/.config/nom-de-git/config.toml
eq "config.toml cannot be read, report: that one line, exit 2" "$(asu $NDG)" "$CR/config.toml
exit 2"
eq "config.toml cannot be read, apply: that one line, exit 2"  "$(asu $NDG apply)" "$CR/config.toml
exit 2"
chmod 644 /root/.config/nom-de-git/config.toml; chmod 000 /root/.config/nom-de-git/places; : > /root/gh.log
eq "places cannot be read, report: that one line, exit 2"      "$(asu $NDG)" "$CR/places
exit 2"
eq "places cannot be read, wrapper: that one line, exit 1, and gh is not run" "$(asu gh repo list)/$(cat /root/gh.log)" "$CR/places
exit 1/"
snap() { find $G -exec stat -c '%n %i %s %Y %a' {} + | sort; find $G -type f -exec cksum {} + | sort; }
sed -i 's/me@new/me@other/' $G/config.toml; chown u $G/config.toml; S=$(snap)   # apply now has something to write
eq "places cannot be read, apply: that one line, exit 2"       "$(asu $NDG apply)" "$CR/places
exit 2"
eq "and apply changed nothing"                                "$(snap)" "$S"
chmod 644 $G/places; chmod 000 $G/work.gitconfig; S=$(snap)
eq "an account file cannot be read, apply: that one line, exit 2" "$(asu $NDG apply)" "$CR/work.gitconfig
exit 2"
eq "and apply changed nothing"                                "$(snap)" "$S"
chmod 644 $G/work.gitconfig; chown -R root /root
mv /usr/bin/gh /root/gh.away; mv /root/real/gh /root/real-gh.away
eq "https helper, no gh: the same line" "$(printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 git -C work/r credential fill 2>&1 >/dev/null | grep '^ndg:')" "ndg: cannot find gh"
eq "wrapper, no gh: one line, exit 127" "$(cd work/r && err gh repo list; cd /root/work/r && gh repo list >/dev/null 2>&1; echo $?)" "ndg: cannot find gh
127"
done_spike
