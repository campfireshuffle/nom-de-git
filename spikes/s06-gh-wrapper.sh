# CLAIM: with several accounts logged in, a wrapper named gh, first on PATH, runs the real gh as the
# account git picks for the current repo, using GH_TOKEN, without changing gh's active account or anything
# else gh stores. What "acts as" means is read from what the real gh was handed: a logging layer in front
# of the real gh records the GH_TOKEN of each call. It hands gh the github.com token, asked for by name. When
# GH_HOST is set to anything at all it steps aside, never reading the value: gh sends
# GH_TOKEN to a *.ghe.com host too, and gh's own reading of GH_HOST is not copied. So every non-empty value,
# github.com itself included, runs gh untouched with no token; an empty one is as unset. An account logged in
# to another host only gets nothing.
# MUTANTS: 4   (1: the wrapper is not on PATH; 2: its token lookup does not name github.com, so gh's own
#               default host is asked; 3: it ignores GH_HOST; 4: it reads the value: github.com counts as unset)
. /spikes/lib.sh
account alice me@home; account bob me@work
gh_two_accounts
layout alice 'folder:bob:~/work/'
REAL=/usr/bin/gh
gh_logged
mut 1 || PATH=$G/bin:$PATH
mut 2 && export NDG_BREAK=no-hostname
mut 3 && export NDG_BREAK=ignores-GH_HOST
mut 4 && export NDG_BREAK=reads-GH_HOST
mkdir -p work other; git init -q work/r; git init -q other/r
before=$(md5sum .config/gh/hosts.yml)
eq "real gh: token of a named account, offline"  "$($REAL auth token --user bob)" tokB
eq "real gh: GH_TOKEN beats the active account"  "$(GH_TOKEN=zzz $REAL auth token)" zzz
eq "in bob's folder the wrapper acts as bob"     "$(as work/r config get git_protocol)" tokB
eq "elsewhere it acts as the default"            "$(as other/r config get git_protocol)" tokA
eq "gh's stored state is untouched"              "$(md5sum .config/gh/hosts.yml)" "$before"
eq "real gh: GH_TOKEN is sent to a *.ghe.com host too" "$(GH_HOST=acme.ghe.com GH_TOKEN=zzz $REAL auth token)" zzz
gh_other_host bob alice   # both are logged in to another host too, with other tokens
# host V: in bob's folder with GH_HOST=V, every call the real gh received, each with the GH_TOKEN it was handed
host() { : > /root/gh.log; (cd work/r && GH_HOST=$1 timeout 20 gh config get git_protocol >/dev/null 2>&1); cat /root/gh.log; }
UNTOUCHED="config get git_protocol|GH_TOKEN=unset"
nl='
'
eq "GH_HOST=github.com: gh runs untouched, handed nothing"        "$(host github.com)" "$UNTOUCHED"
eq "GH_HOST=GITHUB.COM: the same"                                 "$(host GITHUB.COM)" "$UNTOUCHED"
eq "GH_HOST=Gİthub.com (U+0130): the same"                        "$(host Gİthub.com)" "$UNTOUCHED"
eq "GH_HOST=github.com and a newline: the same"                   "$(host "github.com$nl")" "$UNTOUCHED"
eq "GH_HOST=acme.ghe.com: the same"                               "$(host acme.ghe.com)" "$UNTOUCHED"
eq "GH_HOST=ghe.example: the same"                                "$(host ghe.example)" "$UNTOUCHED"
eq "GH_HOST empty: as unset, bob's token"                         "$(host '')" "auth token --hostname github.com --user bob|GH_TOKEN=unset${nl}config get git_protocol|GH_TOKEN=tokB"
: > .config/gh/hosts.yml; gh_other_host bob alice   # now logged in to that other host only
eq "logged in to another host only: the wrapper hands gh nothing" "$(as work/r config get git_protocol)" unset
eq "and the command never reached gh" "$(gh_saw)" "auth token --hostname github.com --user bob|GH_TOKEN=unset"
done_spike
