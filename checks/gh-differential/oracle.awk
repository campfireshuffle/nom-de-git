# The oracle. It knows the rule and git's answers, and nothing about the wrapper.
# The rule: a place has exactly one identity, and gh runs as it whatever the command names. So the
# expected account E is always P, the account git gives the place. The oracle never looks at a case's
# args, and no longer uses what the generator says the command names to pick E: that is read only so a
# disagreement can be described ("ran as the named account").
# Inputs (files named by -v):
#   places   id, inrepo (did `git rev-parse --git-dir` succeed there), account (git's answer there; outside a repo,
#            git's answer for a new repo made there), remotes (unused by the rule)
#   named    a name as a case spells it, is-login (is it the login of an account), account (that account, else the default)
#   dflt     git's answer with no repo and no remote
# Output: the case line plus: kind E ALT P N D inrepo out L (L: is the name an account's login, 1/0/-)
#   kind  tok (gh gets E's token) | stop (E is logged out: gh never gets the command) | auth | preset (both: token
#         untouched; preset also covers any non-empty GH_HOST, where gh runs untouched)
#   ALT   always - : the rule leaves no choice
#   out   the account logged out for this case, or - (it is always the place's account)
BEGIN { FS = OFS = "\t"
  while ((getline l < places) > 0) { split(l, f, "\t"); inrepo[f[1]] = f[2]; acct[f[1]] = f[3] }
  while ((getline l < named) > 0) { split(l, f, "\t"); listed[f[1]] = f[2]; oacct[f[1]] = f[3] } }
{ p = $2; how = $3; hv = $6; pre = $7; named = $9; hostset = ($8 ~ /^GH_HOST=./) # any value at all; empty is as unset
  P = acct[p]; E = P; ALT = "-"; N = "-"; L = "-"
  if (named != "-") { o = substr(named, 1, index(named, "/") - 1); N = oacct[o]; L = listed[o] }
  kind = "tok"
  if (how == "auth") kind = "auth"; else if (pre != "-" || hostset) kind = "preset"; else if (hv == "out") kind = "stop"
  out = "-"; if (hv == "out") out = P
  print $0, kind, E, ALT, P, N, dflt, inrepo[p], out, L }
