. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g bun >/dev/null 2>&1
echo "node $(node -v) bun $(bun --version)"
export BUN_INSTALL_CACHE_DIR=/bcache
FL="--lockfile-only --ignore-scripts"
run() { l=$1; d=$2; shift 2
  hdr "$l"; snap /w/top
  ( cd "$d" && echo "cwd: ${d#/w/}  cmd: $*"; timeout 90 "$@" ; echo "exit: $?" ) 2>&1 | sed 's/^/  /' | head -${HM:-14}
  after /w/top; }
lockit() { ( cd /w/$1 && bun install --lockfile-only --ignore-scripts >/dev/null 2>&1 ); }
mkproj() { mkdir -p "$1"; printf '{"name":"%s","version":"1.0.0","dependencies":{"ms":"2.0.0"}}\n' "$2" > "$1/package.json"; }

setup() { fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; }
setup; lockit top/repo; lockit top/repo/frontend
run "R4a-1 nested frontend with own bun.lock, repo no workspaces" /w/top/repo/frontend bun add left-pad $FL
echo "frontend/package.json: $(tr -d '\n ' < /w/top/repo/frontend/package.json)"
setup; lockit top/repo
run "R4a-2 nested frontend, NO own lockfile, repo has bun.lock, no workspaces" /w/top/repo/frontend bun add left-pad $FL
echo "frontend/package.json: $(tr -d '\n ' < /w/top/repo/frontend/package.json)  repo/package.json: $(tr -d '\n ' < /w/top/repo/package.json)"
setup_ws() { fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{"name":"repo","version":"1.0.0","workspaces":["packages/*"],"dependencies":{"ms":"2.0.0"}}\n' > top/repo/package.json
  printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json; mkproj top/repo/frontend frontend; }
setup_ws; lockit top/repo; lockit top/repo/frontend
run "R4a-3 workspaces [packages/*] not matching frontend; frontend has own bun.lock" /w/top/repo/frontend bun add left-pad $FL
echo "frontend/package.json: $(tr -d '\n ' < /w/top/repo/frontend/package.json)"
setup_ws; lockit top/repo
run "R4a-4 workspaces [packages/*] not matching frontend; frontend has NO lockfile" /w/top/repo/frontend bun add left-pad $FL
echo "frontend/package.json: $(tr -d '\n ' < /w/top/repo/frontend/package.json)  repo/package.json: $(tr -d '\n ' < /w/top/repo/package.json)"
setup_ws; lockit top/repo
run "R4a-5 control: from member a" /w/top/repo/packages/a bun add left-pad $FL
echo "a/package.json: $(tr -d '\n ' < /w/top/repo/packages/a/package.json)"
setup_ws; lockit top/repo; mkdir -p top/repo/frontend/src/node_modules
run "R4a-6 from frontend/src with empty node_modules (frontend has no lockfile; workspaces do not match)" /w/top/repo/frontend/src bun add left-pad $FL
( cd /w/top/repo/frontend/src; find . | sort | sed 's/^/  src: /' )

# registry
BF='[install.scopes]
"@hgdead" = { url = "http://127.0.0.1:9/" }'
E="bun add @hgdead/foo $FL"
setup; lockit top/repo; lockit top/repo/frontend; echo "$BF" > top/repo/bunfig.toml
run "R4b-1 bunfig.toml scope at repo/ (above frontend, own project); run in frontend" /w/top/repo/frontend $E
setup; lockit top/repo; lockit top/repo/frontend; echo "$BF" > top/bunfig.toml
run "R4b-2 bunfig.toml scope in folder above repo/; run in frontend" /w/top/repo/frontend $E
setup; lockit top/repo; lockit top/repo/frontend; echo "$BF" > top/repo/frontend/bunfig.toml
run "R4b-3 control: bunfig.toml in frontend" /w/top/repo/frontend $E
setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/.npmrc
run "R4b-4 .npmrc scope at repo/ (above frontend); run in frontend" /w/top/repo/frontend $E
setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/.npmrc
run "R4b-5 .npmrc scope in folder above repo/; run in frontend" /w/top/repo/frontend $E
setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/frontend/.npmrc
run "R4b-6 control: .npmrc in frontend" /w/top/repo/frontend $E
setupw() { fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{"name":"repo","version":"1.0.0","workspaces":["packages/*"]}\n' > top/repo/package.json
  printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json; lockit top/repo; }
setupw; echo "$BF" > top/repo/bunfig.toml
run "R4b-7 workspace: bunfig.toml at root; run in member a" /w/top/repo/packages/a $E
setupw; echo "$BF" > top/repo/packages/a/bunfig.toml
run "R4b-8 workspace: bunfig.toml ONLY in member a; run in member a" /w/top/repo/packages/a $E
setupw; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/packages/a/.npmrc
run "R4b-9 workspace: .npmrc ONLY in member a; run in member a" /w/top/repo/packages/a $E
setupw; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/.npmrc
run "R4b-10 workspace: .npmrc at root; run in member a" /w/top/repo/packages/a $E
setupw; echo "$BF" > top/bunfig.toml
run "R4b-11 workspace: bunfig.toml above the workspace root; run in member a" /w/top/repo/packages/a $E
