# Case generator. Input: places.tsv. Output: one case per line, tab-separated:
#   id place how label rel hv pre ghrepo named pin args
# how    how the command names a repo: none flag env url bare nonrepo auth. None of them may
#        switch the account; they are the cases that must NOT switch.
# rel    what the named repo is: listed unlisted self sibling -
# hv     gh's store: all (everyone logged in) or out (the account the rule picks is logged out)
# pre    a token already in the environment: - GH_TOKEN GITHUB_TOKEN
# named  OWNER/NAME the command names, as the generator built it (the oracle never parses args)
# pin    strict, or either / either-outside where the rule does not say (see CONTRIBUTING.md)
# args   gh's arguments, joined by the unit separator (octal 037)
function rnd(n) { return int(rand() * n) }
function pick(s,  a, n) { n = split(s, a, " "); return a[rnd(n) + 1] }
function spell(s,  r) { r = rnd(5); if (r == 0) return toupper(s); if (r == 1) return toupper(substr(s, 1, 1)) substr(s, 2); return s }
function vform(o, n,  r) { r = rnd(6)
  if (r == 0) return "github.com/" o "/" n; if (r == 1) return "https://github.com/" o "/" n
  if (r == 2) return "https://github.com/" o "/" n ".git"; if (r == 3) return "git@github.com:" o "/" n ".git"
  return o "/" n }
function flag(v,  r) { r = rnd(4) # sets FL to the form: sp `-R x`, att `-Rx`, long `--repo x`, eq `--repo=x` (seq `-R=x` comes from the second pass)
  if (r == 0) { FL = "sp"; return "-R" US v } if (r == 1) { FL = "att"; return "-R" v }
  if (r == 2) { FL = "long"; return "--repo" US v } FL = "eq"; return "--repo=" v }
function withflag(f,  r) { r = rnd(4)
  if (r == 0) return "pr" US "list" US f; if (r == 1) return "issue" US "view" US "12" US f
  if (r == 2) return "pr" US "view" US f US "5" US "--comments"; return "run" US "list" US f US "--limit" US "5" }
function urlcmd(o, n,  r) { r = rnd(7) # sets UL to the form
  if (r == 0) { UL = "pr-view"; return "pr" US "view" US "https://github.com/" o "/" n "/pull/5" }
  if (r == 1) { UL = "repo-view"; return "repo" US "view" US "https://github.com/" o "/" n }
  if (r == 2) { UL = "issue-view"; return "issue" US "view" US "https://github.com/" o "/" n "/issues/12#issuecomment-1" }
  if (r == 3) { UL = "repo-clone-scp"; return "repo" US "clone" US "git@github.com:" o "/" n ".git" }
  if (r == 4) { UL = "repo-clone-ssh"; return "repo" US "clone" US "ssh://git@github.com/" o "/" n ".git" }
  if (r == 5) { UL = "repo-clone-https"; return "repo" US "clone" US "https://github.com/" o "/" n ".git" }
  UL = "browse"; return "browse" US "https://github.com/" o "/" n "/blob/main/src/a.c" }
function nocmd(  r) { r = rnd(5)
  if (r == 0) return "pr" US "list"; if (r == 1) return "repo" US "list"; if (r == 2) return "status"
  if (r == 3) return "issue" US "view" US "12"; return "run" US "list" US "--limit" US "5" }
function emit(how, label, rel, hv, pre, ghrepo, named, pin, args) {
  if (keep < 1 && rand() >= keep) return
  printf "s%s-%05d\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", seed, ++N, p, how, label, rel, hv, pre, ghrepo, named, pin, args }
function name_for(rel,  a, k, r, o, n) { # sets O and NM for a relation to the place p
  if (rel == "listed") { O = spell(pick(LISTED)); NM = pick(NAMES); return }
  if (rel == "unlisted") { O = spell(pick(UNLISTED)); NM = pick(NAMES); return }
  k = split(rem[p], a, ","); r = a[rnd(k) + 1]; o = substr(r, 1, index(r, "/") - 1); n = substr(r, index(r, "/") + 1)
  if (rel == "self") { O = spell(o); NM = spell(n); if (O == o && NM == n) O = toupper(o); return }
  O = spell(o); NM = (rnd(2) && length(n) > 1) ? substr(n, 1, length(n) - 1) : n "x" } # sibling: same owner, another repo
BEGIN { FS = "\t"; US = sprintf("%c", 31); srand(seed)
  LISTED = "alice bob acme carol initech shared"; UNLISTED = "zed acm acmee"; NAMES = "widget gadget infra.docs my-app" }
{ place[np++] = $1; rem[$1] = $5 }
END {
  for (i = 0; i < np; i++) { p = place[i]; hasrem = (rem[p] != "-")
    emit("none", "-", "-", "all", "-", "-", "-", "strict", nocmd()); emit("none", "-", "-", "all", "-", "-", "-", "strict", nocmd())
    nr = split("listed listed unlisted" (hasrem ? " self sibling" : ""), R, " ")
    for (j = 1; j <= nr; j++) { rel = R[j]
      name_for(rel); a = withflag(flag(vform(O, NM))); emit("flag", FL, rel, "all", "-", "-", O "/" NM, "strict", a)
      name_for(rel); emit("env", "-", rel, "all", "-", vform(O, NM), O "/" NM, "strict", rnd(2) ? "pr" US "list" : "issue" US "view" US "12")
      name_for(rel); a = urlcmd(O, NM); emit("url", UL, rel, "all", "-", "-", O "/" NM, "strict", a)
    }
    nb = split("listed unlisted" (hasrem ? " self" : ""), R, " ")
    for (j = 1; j <= nb; j++) { rel = R[j]
      name_for(rel); emit("bare", "repo-clone", rel, "all", "-", "-", O "/" NM, "strict", "repo" US "clone" US O "/" NM (rnd(2) ? US "dest" : ""))
      name_for(rel); emit("bare", "repo-view", rel, "all", "-", "-", O "/" NM, "strict", "repo" US "view" US O "/" NM)
    }
    name_for("listed"); emit("bare", "repo-fork", "listed", "all", "-", "-", O "/" NM, "strict", "repo" US "fork" US O "/" NM)
    # arguments shaped like OWNER/NAME that are not repos
    name_for("listed"); emit("bare", "pr-checkout", "listed", "all", "-", "-", O "/fix-1", "either-outside", "pr" US "checkout" US O "/fix-1")
    name_for("listed"); emit("bare", "head", "listed", "all", "-", "-", O "/fix", "either-outside", "pr" US "create" US "--head" US O "/fix")
    name_for("listed"); emit("bare", "label", "listed", "all", "-", "-", O "/infra", "either-outside", "issue" US "list" US "--label" US O "/infra")
    name_for("listed"); emit("bare", "file", "listed", "all", "-", "-", O "/build.zip", "either-outside", "release" US "upload" US "v1" US O "/build.zip")
    emit("bare", "branch", "unlisted", "all", "-", "-", "feature/x", "strict", "pr" US "checkout" US "feature/x")
    # arguments that mention a listed owner but name no repo under any reading
    name_for("listed"); emit("nonrepo", "head-colon", "-", "all", "-", "-", "-", "strict", "pr" US "create" US "--head" US O ":fix")
    name_for("listed"); emit("nonrepo", "api-path", "-", "all", "-", "-", "-", "strict", "api" US "repos/" O "/" NM)
    name_for("listed"); emit("nonrepo", "repo-list-owner", "-", "all", "-", "-", "-", "strict", "repo" US "list" US O)
    name_for("listed"); emit("nonrepo", "search-owner", "-", "all", "-", "-", "-", "strict", "search" US "prs" US "--owner" US O)
    name_for("listed"); emit("nonrepo", "head-attached", "-", "all", "-", "-", "-", "strict", "pr" US "create" US "--head=" O "/fix")
    name_for("listed"); emit("nonrepo", "title", "-", "all", "-", "-", "-", "strict", "issue" US "create" US "--title" US "fix " O "/" NM " crash")
    name_for("listed"); emit("nonrepo", "other-host-url", "-", "all", "-", "-", "-", "strict", "repo" US "view" US "https://gitlab.com/" O "/" NM)
    name_for("listed"); emit("flag", "other-host", "listed", "all", "-", "-", O "/" NM, "either", "pr" US "list" US "-R" US "gitlab.com/" O "/" NM)
    # gh auth
    emit("auth", "status", "-", "all", "-", "-", "-", "strict", "auth" US "status")
    emit("auth", "token", "-", "all", "-", "-", "-", "strict", "auth" US "token")
    emit("auth", "setup-git", "-", "all", "-", "-", "-", "strict", "auth" US "setup-git")
    name_for("listed"); emit("auth", "status-ghrepo", "-", "all", "-", O "/" NM, "-", "strict", "auth" US "status")
    # a flag and GH_REPO together: gh itself obeys the flag
    name_for("listed"); o1 = O; n1 = NM; name_for("listed")
    a = withflag(flag(vform(o1, n1))); emit("flag", "and-env+" FL, "listed", "all", "-", vform(O, NM), o1 "/" n1, "strict", a)
    # a token already in the environment
    name_for("listed"); pre = rnd(2) ? "GH_TOKEN" : "GITHUB_TOKEN"
    if (rnd(2)) emit("none", "preset", "-", "all", pre, "-", "-", "strict", nocmd())
    else { a = withflag(flag(vform(O, NM))); emit("flag", "preset+" FL, "listed", "all", pre, "-", O "/" NM, "strict", a) }
    # the account the rule picks is logged out of gh
    emit("none", "-", "-", "out", "-", "-", "-", "strict", nocmd())
    name_for("listed"); a = withflag(flag(vform(O, NM))); emit("flag", FL, "listed", "out", "-", "-", O "/" NM, "strict", a)
    name_for("listed"); emit("bare", "repo-clone", "listed", "out", "-", "-", O "/" NM, "strict", "repo" US "clone" US O "/" NM)
    if (rnd(2)) emit("auth", "status", "-", "out", "-", "-", "-", "strict", "auth" US "status")
    else emit("none", "preset", "-", "out", "GH_TOKEN", "-", "-", "strict", nocmd())
  }
  # A second pass, added after the committed seeds existed. It draws its random numbers after every case
  # above, so those cases, and their ids, are exactly what they were. The `-R=x` form, which gh accepts.
  for (i = 0; i < np; i++) { p = place[i]; hasrem = (rem[p] != "-")
    nr = split("listed unlisted" (hasrem ? " self sibling" : ""), R, " ")
    for (j = 1; j <= nr; j++) { rel = R[j]
      name_for(rel); emit("flag", "seq", rel, "all", "-", "-", O "/" NM, "strict", withflag("-R=" vform(O, NM))) }
    name_for("listed"); emit("flag", "seq", "listed", "out", "-", "-", O "/" NM, "strict", withflag("-R=" vform(O, NM)))
    # a github.com link as the VALUE of a flag (a comment body), and GH_HOST set in the environment
    # (the ghrepo column carries it as GH_HOST=...; inside.sh exports it)
    name_for("listed"); emit("url", "flag-value", "listed", "all", "-", "-", O "/" NM, "strict", "issue" US "comment" US "3" US "--body" US "https://github.com/" O "/" NM "/pull/9")
    emit("none", "gh-host", "-", "all", "-", "GH_HOST=github.com", "-", "strict", nocmd())
  }
  # A third pass, drawn after both: GH_HOST set, where gh runs untouched whatever the value says:
  # another host, and github.com spelt in any letter case, github.com itself included; each with everyone logged
  # in and with the place's account logged out (it must still pass through, not stop). And GH_HOST empty, which
  # is as unset: the place's token, or a stop when its account is logged out.
  OTHER = "acme.ghe.com ACME.GHE.COM ghe.example Ghe.Example"; GHCOM = "github.com www.github.com api.github.com"
  for (i = 0; i < np; i++) { p = place[i]
    emit("none", "other-host", "-", "all", "-", "GH_HOST=" pick(OTHER), "-", "strict", nocmd())
    emit("none", "other-host", "-", "out", "-", "GH_HOST=" pick(OTHER), "-", "strict", nocmd())
    emit("none", "github-host", "-", "all", "-", "GH_HOST=" spell(pick(GHCOM)), "-", "strict", nocmd())
    emit("none", "github-host", "-", "out", "-", "GH_HOST=" spell(pick(GHCOM)), "-", "strict", nocmd())
    emit("none", "empty-host", "-", pick("all out"), "-", "GH_HOST=", "-", "strict", nocmd())
  }
}
