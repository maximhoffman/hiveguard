. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
[ -n "$NPM11" ] && npm i -g npm@11 >/dev/null 2>&1; export npm_config_fetch_retries=0 npm_config_fetch_retry_mintimeout=100 npm_config_fetch_retry_maxtimeout=100
echo "node $(node -v) npm $(npm -v)"
FL="--package-lock-only --ignore-scripts --no-audit --no-fund"
mkproj() { # dir name  -> package.json with ms dep
  mkdir -p "$1"; printf '{"name":"%s","version":"1.0.0","dependencies":{"ms":"2.0.0"}}\n' "$2" > "$1/package.json"; }
lockit() { ( cd "$1" && npm install $FL >/dev/null 2>&1 ); }

run() { # label dir args...
  l=$1; d=$2; shift 2
  hdr "$l"; snap /w/top
  ( cd "$d" && echo "cwd: ${d#/w/}  cmd: $*"; "$@" ; echo "exit: $?" ) 2>&1 | sed 's/^/  /'
  after /w/top
  [ -n "$SHOWMANIFEST" ] && true
}

# ---- (a) frontend with its own lockfile, repo without workspaces
fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend
lockit top/repo; lockit top/repo/frontend
run "R1a-1 own lockfile, repo has no workspaces" /w/top/repo/frontend npm install left-pad $FL
# (b) without frontend lockfile
fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; lockit top/repo
run "R1b-1 no frontend lockfile, repo has lockfile, no workspaces" /w/top/repo/frontend npm install left-pad $FL
# (c) workspaces not matching
fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{"name":"repo","version":"1.0.0","workspaces":["packages/*"],"dependencies":{"ms":"2.0.0"}}\n' > top/repo/package.json
printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json
mkproj top/repo/frontend frontend; lockit top/repo; lockit top/repo/frontend
run "R1c-1 workspaces [packages/*] (not matching frontend), frontend has own lockfile" /w/top/repo/frontend npm install left-pad $FL
fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{"name":"repo","version":"1.0.0","workspaces":["packages/*"],"dependencies":{"ms":"2.0.0"}}\n' > top/repo/package.json
printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json
mkproj top/repo/frontend frontend; lockit top/repo
run "R1c-2 workspaces [packages/*] (not matching frontend), frontend has NO lockfile" /w/top/repo/frontend npm install left-pad $FL
# control: frontend IS a member
fresh; mkdir top; mkdir -p top/repo/frontend; printf '{"name":"repo","version":"1.0.0","workspaces":["frontend"],"dependencies":{"ms":"2.0.0"}}\n' > top/repo/package.json
printf '{"name":"frontend","version":"1.0.0"}\n' > top/repo/frontend/package.json; lockit top/repo
run "R1c-3 control: frontend listed in workspaces" /w/top/repo/frontend npm install left-pad $FL
# (d) from frontend/src with empty node_modules
fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; lockit top/repo; lockit top/repo/frontend
mkdir -p top/repo/frontend/src/node_modules
run "R1d-1 from frontend/src, empty frontend/src/node_modules" /w/top/repo/frontend/src npm install left-pad $FL
echo "listing of frontend/src after:"; ( cd /w/top/repo/frontend/src; find . | sort | sed 's/^/  /' )
fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; lockit top/repo; lockit top/repo/frontend
mkdir -p top/repo/frontend/src
run "R1d-2 control: from frontend/src, no node_modules" /w/top/repo/frontend/src npm install left-pad $FL
echo "package.json written in frontend/src? $(ls /w/top/repo/frontend/src)"
fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; lockit top/repo; lockit top/repo/frontend
mkdir -p top/repo/frontend/src/node_modules/.bin
run "R1d-3 from frontend/src, node_modules with a file in it" /w/top/repo/frontend/src npm install left-pad $FL
echo "frontend/src after:"; ( cd /w/top/repo/frontend/src; find . | sort | sed 's/^/  /' )

# (e) registry scopes: ask for @hgdead/foo, scope pointed at dead registry
DEAD='@hgdead:registry=http://127.0.0.1:9/'
E="npm install @hgdead/foo $FL"
setup_e() { fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; lockit top/repo; lockit top/repo/frontend; }
setup_e; echo "$DEAD" > top/repo/.npmrc
run "R1e-1 .npmrc with dead scope at repo/ (above project frontend; repo is a non-workspace project); run in frontend" /w/top/repo/frontend $E
setup_e; echo "$DEAD" > top/.npmrc
run "R1e-2 .npmrc with dead scope in the folder above repo/; run in frontend" /w/top/repo/frontend $E
setup_e; echo "$DEAD" > top/repo/frontend/.npmrc
run "R1e-3 control: .npmrc in frontend itself" /w/top/repo/frontend $E
setup_e; echo "$DEAD" > top/.npmrc; rm top/repo/package.json top/repo/package-lock.json
run "R1e-4 .npmrc above, no manifest at repo/ (frontend is the top project); run in frontend" /w/top/repo/frontend $E
# workspace member
setupw() { fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{"name":"repo","version":"1.0.0","workspaces":["packages/*"]}\n' > top/repo/package.json
  printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json; lockit top/repo; }
setupw; echo "$DEAD" > top/repo/.npmrc
run "R1e-5 workspace: .npmrc at workspace root; run in member packages/a" /w/top/repo/packages/a $E
setupw; echo "$DEAD" > top/repo/packages/a/.npmrc
run "R1e-6 workspace: .npmrc ONLY in member packages/a; run in member" /w/top/repo/packages/a $E
setupw; echo "$DEAD" > top/repo/packages/a/.npmrc
run "R1e-7 workspace: .npmrc ONLY in member; run at root with -w a" /w/top/repo $E -w a
setupw; echo "$DEAD" > top/.npmrc
run "R1e-8 workspace: .npmrc in folder above the workspace root; run in member" /w/top/repo/packages/a $E

# (f) yarn.lock hint
mkyl() { # pins ms 2.0.0 in yarn.lock
  ms_int=$(npm view ms@2.0.0 dist.integrity); ms_res=$(npm view ms@2.0.0 dist.tarball)
  cat > "$1/yarn.lock" <<YL
# THIS IS AN AUTOGENERATED FILE. DO NOT EDIT THIS FILE DIRECTLY.
# yarn lockfile v1


ms@^2.0.0:
  version "2.0.0"
  resolved "$ms_res"
  integrity $ms_int
YL
}
fresh; mkdir top; mkdir -p top/proj; printf '{"name":"proj","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}\n' > top/proj/package.json; mkyl top/proj
run "R1f-1 yarn.lock pins ms 2.0.0 (range ^2.0.0), no npm lockfile" /w/top/proj npm install left-pad $FL
echo "ms in new package-lock: $(grep -A1 '"node_modules/ms"' top/proj/package-lock.json | tr -d '\n ')"
fresh; mkdir top; mkdir -p top/proj; printf '{"name":"proj","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}\n' > top/proj/package.json
run "R1f-2 control: no yarn.lock, no npm lockfile" /w/top/proj npm install left-pad $FL
echo "ms in new package-lock: $(grep -A1 '"node_modules/ms"' top/proj/package-lock.json | tr -d '\n ')"
fresh; mkdir top; mkdir -p top/proj; printf '{"name":"proj","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}\n' > top/proj/package.json; mkyl top/proj
cp top/proj/yarn.lock /tmp/yl.before
run "R1f-3 yarn.lock written by npm? (compare bytes)" /w/top/proj npm install left-pad $FL
cmp top/proj/yarn.lock /tmp/yl.before && echo "yarn.lock unchanged by npm"

# (g) package-lock=false
fresh; mkdir top; mkproj top/proj proj; lockit top/proj
echo 'package-lock=false' > top/proj/.npmrc
run "R1g-1 package-lock=false + --package-lock-only, project WITH existing lockfile" /w/top/proj npm install left-pad $FL
fresh; mkdir top; mkproj top/proj proj
echo 'package-lock=false' > top/proj/.npmrc
run "R1g-2 package-lock=false + --package-lock-only, project WITHOUT lockfile" /w/top/proj npm install left-pad $FL
echo "manifest after: $(cat top/proj/package.json | tr -d '\n ')"
