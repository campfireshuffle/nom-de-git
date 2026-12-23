# Builds the world for one seed, inside the container. Sourced by inside.sh after /spikes/lib.sh.
# Three accounts. The config.toml is the one a person would write and `ndg apply` (the binary, the ONE
# generator) makes every generated file from it, so this world is the layout nom-de-git ships.
# alice is the default; the blocks are written in a seed-chosen order, which must not matter.
#   alice  no folders (the default)
#   bob    folders: ~/work
#   carol  folders: ~/pin/one (one repo, by its own path), ~/work/side/ (inside bob's)
# Folders are the only thing that picks an account. A repo's remotes pick nothing: the repos below keep
# their remotes (bob's and carol's logins, organisations, two at once) so that every case can show a
# remote does NOT switch the account.
# Writes /root/w/places.tsv: id, path, kind and account BY CONSTRUCTION, remotes as typed, description.
# The oracle never reads kind or account from this table; inside.sh only checks git agrees with it.
account alice alice@example.test; account bob bob@example.test; account carol carol@example.test
if [ $((SEED / 2 % 2)) -eq 0 ]; then SECOND=bob; LATER=carol; else SECOND=carol; LATER=bob; fi
folders_of() { case $1 in bob) echo '~/work' ;; carol) echo '~/pin/one,~/work/side/' ;; esac; }
generate alice 'alice|' "$SECOND|$(folders_of $SECOND)" "$LATER|$(folders_of $LATER)" || { echo "CHECK BROKEN: apply refused the world"; exit 2; }
person_adds_line
if [ $((SEED % 2)) -eq 1 ]; then printf '[alias]\n  st = status\n' >> /root/.gitconfig; fi  # odd seeds: nom-de-git's line is not last
hosts() { # hosts ACCOUNT...  -> gh's store with those accounts logged in, the first one active
  printf 'github.com:\n    git_protocol: ssh\n    users:\n'
  for _a; do printf '        %s:\n            oauth_token: %s\n' $_a "$(tok_of $_a)"; done
  printf '    user: %s\n    oauth_token: %s\n' $1 "$(tok_of $1)"
}
tok_of() { case $1 in alice) echo tokA ;; bob) echo tokB ;; carol) echo tokC ;; esac; }
mkdir -p /root/w/hosts
hosts alice bob carol > /root/w/hosts/all
hosts bob carol > /root/w/hosts/out-alice; hosts alice carol > /root/w/hosts/out-bob; hosts alice bob > /root/w/hosts/out-carol

mkdir -p plain work/proj/sub work/side/deep wor workx/sub pin trees src
ln -s /root/work /root/link
P=/root/w/places.tsv; : > $P
place() { printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "/root/$2" "$3" "$4" "${5:--}" "$6" >> $P; }
repo() { _d=$1; shift; git init -q "/root/$_d"; while [ $# -gt 0 ]; do git -C "/root/$_d" remote add "$1" "$2"; shift 2; done; }
place o-plain      plain            outside alice '' 'a plain folder'
place o-home       .                outside alice '' 'the home folder'
place o-work       work             outside bob   '' "bob's config folder ~/work"
place o-work-sub   work/proj/sub    outside bob   '' "a folder deep inside bob's ~/work"
place o-side       work/side        outside carol '' "carol's config folder ~/work/side, inside bob's ~/work"
place o-side-deep  work/side/deep   outside carol '' "a folder inside carol's ~/work/side"
place o-wor        wor              outside alice '' '~/wor, whose name is the start of the config folder ~/work'
place o-workx      workx/sub        outside alice '' 'a folder in ~/workx, whose name starts with the config folder ~/work'
place o-pin        pin              outside alice '' '~/pin, the folder around the single listed repo ~/pin/one'
place o-link       link/proj/sub    outside bob   '' "a folder reached through ~/link, a symlink to bob's ~/work"
repo plain/new;                                                         place r-new        plain/new       repo alice '' 'a new repo with no remote, in a plain folder'
repo work/new;                                                          place r-work-new   work/new        repo bob   '' "a new repo with no remote, in bob's ~/work"
repo src/api origin git@github.com:acme/api.git;                        place r-ssh        src/api         repo alice 'acme/api' "a repo in a plain folder whose remote is git@github.com:acme/api.git"
mkdir -p src/api/pkg/deep;                                              place r-sub        src/api/pkg/deep repo alice 'acme/api' "a subfolder of the acme/api repo, in a plain folder"
repo src/site origin https://github.com/initech/Site.git;               place r-https      src/site        repo alice 'initech/Site' "a repo in a plain folder whose remote is https://github.com/initech/Site.git"
                                                                        place r-gitdir     src/site/.git   repo alice 'initech/Site' "the .git folder of the initech/Site repo, in a plain folder"
repo src/dots origin https://github.com/carol/dots;                     place r-dots       src/dots        repo alice 'carol/dots' "a repo in a plain folder whose remote is https://github.com/carol/dots (carol's login)"
repo src/loud origin git@github.com:ACME/Loud.git;                      place r-loud       src/loud        repo alice 'ACME/Loud' "a repo in a plain folder whose remote is git@github.com:ACME/Loud.git"
repo src/tool origin git@github.com:bob/tool.git upstream https://github.com/initech/tool
                                                                        place r-two        src/tool        repo alice 'bob/tool,initech/tool' "a repo in a plain folder with remotes bob/tool and initech/tool"
repo src/fork origin git@github.com:alice/fork.git upstream ssh://git@github.com/acme/fork.git
                                                                        place r-fork       src/fork        repo alice 'alice/fork,acme/fork' "a repo in a plain folder with remotes alice/fork and acme/fork (fork and upstream)"
repo src/zed origin git@github.com:zed/thing.git;                       place r-zed        src/zed         repo alice 'zed/thing' 'a repo in a plain folder whose remote is zed/thing'
repo work/zedlib origin https://github.com/zed/lib.git;                 place r-work-zed   work/zedlib     repo bob   'zed/lib' "a repo in bob's ~/work whose remote is zed/lib"
repo work/side/r origin git@github.com:acme/r.git;                      place r-side-acme  work/side/r     repo carol 'acme/r' "a repo in carol's ~/work/side whose remote is acme/r"
repo pin/one origin git@github.com:acme/one.git;                        place r-ownpath    pin/one         repo carol 'acme/one' "the repo ~/pin/one, listed by its own path under carol, with remote acme/one"
repo src/shared origin https://github.com/shared/x.git;                 place r-shared     src/shared      repo alice 'shared/x' "a repo in a plain folder whose remote is shared/x"
repo work/main origin git@github.com:alice/main.git
git -C work/main -c commit.gpgsign=false -c user.name=x -c user.email=x@x commit -q --allow-empty -m init
git -C work/main worktree add -q /root/trees/wt -b wt 2>/dev/null;      place r-wt-out     trees/wt        repo bob   'alice/main' "a worktree in ~/trees of a repo that lives in bob's ~/work"
git -C src/api -c commit.gpgsign=false -c user.name=x -c user.email=x@x commit -q --allow-empty -m init
git -C src/api worktree add -q /root/work/side/wt -b wt 2>/dev/null;    place r-wt-in      work/side/wt    repo alice 'acme/api' "a worktree placed in carol's ~/work/side of a repo that lives in a plain folder"
git init -q --bare work/bare.git;                                       place r-bare       work/bare.git   repo bob   '' "a bare repo in bob's ~/work"
