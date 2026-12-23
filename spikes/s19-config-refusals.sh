# CLAIM: a config that is wrong anywhere is refused whole, by both commands: exit 2, nothing on stdout, one
# line on stderr `ndg: config.toml line N: <reason>` with no full stop, and every generated file as
# it was. Refused: an unknown key, a key set twice, a value of the wrong type, a line that cannot be read, a
# label outside a-z 0-9 - _, a label used twice, no block, a missing or unknown `default`, a block without
# github, name or email, a `github` that is not a GitHub login (so nothing typed there can reach a shell), a
# block with both ssh_command and key, a folder that does not start with ~/ or /, a folder with a backslash
# or with a TAB or any other control character, and one folder under two accounts (also when a link leads to it). NOT refused: any label that fits the
# letters rule, `rules`, `gitconfig`, `places` and `bin` included, because no label can collide with a
# generated file; and two blocks with the same login (s22). A good config with comments and blank lines is
# accepted. So is full TOML: literal and multi-line strings, a list over several lines with comments.
# MUTANT: the config is not checked.
. /spikes/lib.sh
mutant && export NDG_BREAK=no-checks
account personal a@x alice; account work b@x bob; gh_two_accounts
mkdir -p work; ln -s /root/work /root/lnk; git init -q work/r
layout personal 'folder:work:~/work'
gen() { (cd $G && find . -type f ! -name config.toml -exec cksum {} + | sort; find . ! -name config.toml -exec stat -c '%n %i' {} + | sort); }
BASE=$(gen)
HEAD='default = "personal"

[personal]
github = "alice"
name = "A"
email = "a@x"

[work]
github = "bob"
name = "B"
email = "b@x"'
# refused NAME REASON: the config is on stdin
refused() { cat > $G/config.toml
  ao=$(ndg apply 2>/root/ea); ar=$?; ro=$(cd work/r && ndg 2>/root/er); rr=$?
  eq "$1" "apply $ar [$ao] $(cat /root/ea) | report $rr [$ro] $(cat /root/er) | $([ "$(gen)" = "$BASE" ] && echo files-same || echo files-CHANGED)" \
          "apply 2 [] ndg: config.toml $2 | report 2 [] ndg: config.toml $2 | files-same"
  case "$(cat /root/ea)" in *.) eq "$1: no full stop" stop none ;; esac; }
tail12() { printf '%s\n%s\n' "$HEAD" "$1"; }   # the two good blocks, then more from line 12
tail12 'color = "red"'              | refused "an unknown key in a block"   'line 12: unknown key color in [work]'
tail12 'email = "c@x"'              | refused "a key set twice"             'line 12: email is set twice in [work]'
tail12 'key = 5'                    | refused "a value that is not a string" 'line 12: key must be a quoted string'
tail12 'folders = "~/work"'         | refused "folders that is not a list"  'line 12: folders must be a list, like ["~/work"]'
tail12 'folders = ["~/a" "~/b"]'    | refused "a list that cannot be read"  'line 12: cannot read the value of folders'
tail12 'this is not a setting'      | refused "a line that cannot be read"  'line 12: cannot read this line'
tail12 'folders = ["work"]'         | refused "a relative folder"           'line 12: folders entry work in [work] must start with ~/ or /'
tail12 'folders = ["~"]'            | refused "a bare ~"                    'line 12: folders entry ~ in [work] must start with ~/ or /'
tail12 'ssh_command = "corp-ssh"
key = "~/.ssh/k"'                   | refused "ssh_command together with key" 'line 8: [work] sets both ssh_command and key: use one'
tail12 '[Work]'                     | refused "a label with a capital"      'line 12: [Work] is not a label: use lower-case letters, digits, - or _'
tail12 '[work]'                     | refused "a label used twice"          'line 12: two blocks are called [work]'
tail12 'folders = ["~/a\\b"]'        | refused "a folder with a backslash"   'line 12: folders entry ~/a\b in [work] has a backslash'
tail12 "$(printf 'folders = ["~/a\tb"]')"   | refused "a folder with a TAB"         'line 12: a folders entry in [work] has a control character'
tail12 "$(printf 'folders = ["~/work", "/srv/a\033[0mb"]')" | refused "a folder with another control character" 'line 12: a folders entry in [work] has a control character'
for bad in 'bob; touch /root/pwned' '-bob' 'bob-' 'bo--b' 'bob smith' 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'; do
  printf '%s\n' "$HEAD" | sed "s|^github = \"bob\"\$|github = \"$bad\"|" | refused "github is not a login: $bad" "line 9: github in [work] is not a GitHub login: $bad"
done
eq "nothing typed as a login was ever run" "$(ls /root/pwned 2>&1 | grep -c 'No such')" 1
tail12 '[side]
name = "S"
email = "s@x"'                      | refused "a block without github"      'line 12: [side] has no github'
tail12 '[side]
github = "carol"
email = "s@x"'                      | refused "a block without name"        'line 12: [side] has no name'
tail12 '[side]
github = "carol"
name = "S"'                         | refused "a block without email"       'line 12: [side] has no email'
tail12 'folders = ["~/work"]
[side]
github = "carol"
name = "S"
email = "s@x"
folders = ["~/work/"]'              | refused "one folder under two accounts" 'line 17: folder /root/work is listed by [work] and [side]'
tail12 'folders = ["~/work"]
[side]
github = "carol"
name = "S"
email = "s@x"
folders = ["~/lnk"]'                | refused "the same folder through a link" 'line 17: folder /root/work is listed by [work] and [side]'
printf 'color = "x"\n%s\n' "$HEAD"  | refused "an unknown key at the top"   'line 1: unknown key color'
printf 'default = "work"\n%s\n' "$HEAD" | refused "default set twice"       'line 2: default is set twice'
printf '%s\n' "$HEAD" | sed 1d      | refused "no default"                  'line 1: default is missing'
printf '%s\n' "$HEAD" | sed 's/^default = .*/default = "nope"/' | refused "a default that names no block" 'line 1: default names no block: nope'
printf 'default = "personal"\n'     | refused "no block at all"             'line 1: there is no account block'
mv /root/.config/nom-de-git/config.toml /root/gone.toml
eq "no config file" "$(ndg apply 2>&1; echo $?)/$(cd work/r && ndg 2>&1; echo $?)/$([ "$(gen)" = "$BASE" ] && echo files-same)" \
   "ndg: no config at /root/.config/nom-de-git/config.toml
2/ndg: no config at /root/.config/nom-de-git/config.toml
2/files-same"
cat > $G/config.toml <<'X'
# my accounts
default = "personal"   # used everywhere else

[personal]
  github = "alice"
  name   = "A # not a comment"
  email  = "a@x"

[work]   # the day job
github = "bob"
name = "B"
email = "b@x"
folders = [ "~/work", ]   # one folder
X
eq "a good config with comments, blank lines and indents is accepted" "$(ndg apply 2>&1; echo $?)" 0
cat >> $G/config.toml <<'X'

[rules]
github = "carol"
name = "R"
email = "r@x"

[gitconfig]
github = "bob-example_corp"
name = "G"
email = "g@x"

[places]
github = "carol"
name = "P"
email = "p@x"

[bin]
github = "carol"
name = "Bn"
email = "bn@x"
X
eq "labels rules, gitconfig, places and bin are accepted, and a managed login with its _suffix" "$(ndg apply 2>&1; echo $?)" 0
eq "and collide with no generated file: git still reads the rules" "$(git -C work/r config user.email)/$(git config -f $G/gitconfig.gitconfig user.name)/$(head -1 $G/places | cut -f1)" "b@x/G/default"
eq "and read right" "$(git -C work/r config user.email)/$(git -C /root config user.name)" "b@x/A # not a comment"
cat > $G/config.toml <<'X'
default = 'personal'
[personal]
github = "alice"
name = 'A "quoted" \name'
email = """a@x"""
[work]
github = "bob"
name = "B"
email = "b@x"
folders = [
  '~/work',   # a literal string
  "~/elsewhere",
]
X
eq "full TOML: literal and multi-line strings, a list over several lines" \
   "$(ndg apply 2>&1; echo $?)/$(git -C work/r config user.email)/$(git -C /root config user.name)/$(grep -c gitdir: $G/gitconfig)" '0/b@x/A "quoted" \name/2'
done_spike
