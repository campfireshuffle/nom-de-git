# CLAIM: the report never asks anything and runs no credential helper. With GIT_ASKPASS, SSH_ASKPASS or
# core.askPass naming a program, with GIT_TERMINAL_PROMPT set either way, with stdin closed, and with the
# account logged out or the person's include line missing (the cases where git has no token to give), the
# report runs no askpass program, waits for nothing, and prints its whole table. Its gh row is the account
# nom-de-git hands gh, logged out or not: the report runs no gh.
# A credential helper of the person's own is never run either. Here one logs every call and would prompt.
# Set in the repo, set for github.com in the repo, set after the include line, or with the include line
# missing, logged out or in, its call log stays empty. Outside a repo too, where git would use the default
# account's helper and then the person's.
# A terminal itself is not attached here: the image has no pseudo-terminal tool.
# MUTANT: the report asks git for the credential, which runs the helpers that apply.
. /spikes/lib.sh
account home me@home alice; account work me@work bob
gh_accounts alice                            # bob is logged out of gh
layout home 'folder:work:~/work'; PATH=$G/bin:$PATH
mkdir -p work; git init -q work/r
printf '#!/bin/sh\necho "$*" >> /root/ask.log\necho typed-by-person\n' > /root/ask; chmod +x /root/ask; : > /root/ask.log
mutant && export NDG_BREAK=report-asks-credential   # git asks for the credential, which runs the helpers that apply
# run VAR=VALUE...: the report in bob's repo with those variables; prints `gh actual / lines / askpass calls`
run() { o=$(cd work/r && env "$@" timeout 20 $NDG </dev/null 2>/dev/null)
  echo "$(printf '%s\n' "$o" | awk -F'\t' '$1 == "gh" { print $3 }')/$(printf '%s\n' "$o" | wc -l | tr -d ' ')/$(wc -l < /root/ask.log | tr -d ' ')"; }
eq "logged out, GIT_ASKPASS set"                    "$(run GIT_ASKPASS=/root/ask)" bob/6/0
eq "logged out, SSH_ASKPASS set"                    "$(run SSH_ASKPASS=/root/ask DISPLAY=:0)" bob/6/0
eq "logged out, both, and GIT_TERMINAL_PROMPT=1"    "$(run GIT_ASKPASS=/root/ask SSH_ASKPASS=/root/ask GIT_TERMINAL_PROMPT=1)" bob/6/0
git -C work/r config core.askPass /root/ask
eq "logged out, core.askPass set in the repo"       "$(run X=1)" bob/6/0
git -C work/r config --unset core.askPass
eq "stdin closed"                                   "$(cd work/r && GIT_ASKPASS=/root/ask $NDG 2>/dev/null <&- | awk -F'\t' '$1 == "gh" { print $3 }')/$(wc -l < /root/ask.log | tr -d ' ')" bob/0
# the person's own helper: it logs every call, then prompts through an askpass program, then answers
printf '#!/bin/sh\necho "$*" >> /root/helper.log\n/root/ask "Password for the helper: " >/dev/null\necho username=from-helper\necho password=x\n' > /root/mine; chmod +x /root/mine; : > /root/helper.log
# hrun: the report in bob's repo; prints `lines / helper calls / askpass calls`
hrun() { o=$(cd work/r && timeout 20 $NDG </dev/null 2>/dev/null)
  echo "$(printf '%s\n' "$o" | wc -l | tr -d ' ')/helper calls $(wc -l < /root/helper.log | tr -d ' ')/askpass $(wc -l < /root/ask.log | tr -d ' ')"; }
NEVER="6/helper calls 0/askpass 0"
git -C work/r config credential.helper /root/mine
eq "a helper of the person's own, set in the repo"                  "$(hrun)" "$NEVER"
git -C work/r config --unset credential.helper; git -C work/r config credential.https://github.com.helper /root/mine
eq "the same, set for github.com in the repo"                       "$(hrun)" "$NEVER"
git -C work/r config --unset credential.https://github.com.helper
printf '[credential]\n\thelper = /root/mine\n' >> /root/.gitconfig
eq "the same, after the include line in ~/.gitconfig"               "$(hrun)" "$NEVER"
gh_accounts alice bob                        # bob logs in
eq "the same, bob logged in"                                        "$(hrun)" "$NEVER"
printf '[credential]\n\thelper = /root/mine\n' > /root/.gitconfig
eq "the same, with the include line missing"                        "$(hrun)" "$NEVER"
: > /root/.gitconfig
gh_accounts alice
eq "the include line missing, GIT_ASKPASS set"      "$(run GIT_ASKPASS=/root/ask)" bob/6/0
eq "nothing was ever typed into the table"          "$(cd work/r && GIT_ASKPASS=/root/ask $NDG 2>/dev/null | grep -c -e typed-by-person -e from-helper)" 0
# outside a repo: the line in place, the person's helper after it, and the default account logged out
person_adds_line; printf '[credential]\n\thelper = /root/mine\n' >> /root/.gitconfig; gh_accounts bob; mkdir -p plain; : > /root/helper.log; : > /root/ask.log
o=$(cd plain && GIT_ASKPASS=/root/ask timeout 20 $NDG </dev/null 2>/dev/null)
eq "outside a repo, the default logged out, GIT_ASKPASS set" "$(printf '%s\n' "$o" | awk -F'\t' '$1 == "gh" { print $3 }')/$(printf '%s\n' "$o" | wc -l | tr -d ' ')/helper calls $(wc -l < /root/helper.log | tr -d ' ')/askpass $(wc -l < /root/ask.log | tr -d ' ')" "alice/2/helper calls 0/askpass 0"
done_spike
