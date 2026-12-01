. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
MODE=$1
mkdir -p /tmp/markers
if [ $MODE = y1 ]; then
  npm i -g yarn@1.22.22 >/dev/null 2>&1
  PM=""
  FL="--ignore-scripts --non-interactive --modules-folder /ytmp/modules --cache-folder /ytmp/cache"
  LOCKIT="yarn install --ignore-scripts --non-interactive --modules-folder /ytmp/modules --cache-folder /ytmp/cache"
else
  export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENABLE_AUTO_PIN=0
  corepack enable >/dev/null 2>&1
  PM='"packageManager":"yarn@4.19.0",'
  export YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false YARN_CACHE_FOLDER=/ytmp/cache YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=/ytmp/global YARN_ENABLE_TELEMETRY=false
  FL="--mode=update-lockfile"
  LOCKIT="yarn install --mode=update-lockfile"
fi
echo "node $(node -v) mode=$MODE yarn: $(cd /tmp && echo '{"packageManager":"yarn@4.19.0"}' > /tmp/package.json; yarn --version 2>&1 | tail -1)"; rm -f /tmp/package.json
run() { l=$1; d=$2; shift 2
  hdr "$l"; snap /w/top
  ( cd "$d" && echo "cwd: ${d#/w/}  cmd: $*"; "$@" ; echo "exit: $?" ) 2>&1 | grep -v '^$' | head -${LINES_MAX:-14} | sed 's/^/  /'
  after /w/top; }
mkproj() { mkdir -p "$1"; printf '{%s"name":"%s","version":"1.0.0","dependencies":{"ms":"2.0.0"}}\n' "$PM" "$2" > "$1/package.json"; }
lockit() { ( cd /w/$1 && { [ $MODE = y4 ] && touch yarn.lock; $LOCKIT >/dev/null 2>&1; } ); }
nm() { find /w /ytmp -name node_modules -maxdepth 6 -prune 2>/dev/null | head; }

# ---- (a)
setup() { fresh; mkdir top; mkproj top/repo repo; mkproj top/repo/frontend frontend; }
setup; lockit top/repo; lockit top/repo/frontend
run "R3a-1 [$MODE] nested frontend with own lockfile, repo no workspaces" /w/top/repo/frontend yarn add left-pad $FL
setup; lockit top/repo
run "R3a-2 [$MODE] nested frontend, NO own lockfile, repo has lockfile, no workspaces" /w/top/repo/frontend yarn add left-pad $FL
echo "frontend/package.json after: $(tr -d '\n ' < /w/top/repo/frontend/package.json)"
setup_ws() { fresh; mkdir top; mkdir -p top/repo/packages/a; printf '{%s"name":"repo","version":"1.0.0","workspaces":["packages/*"],"private":true,"dependencies":{"ms":"2.0.0"}}\n' "$PM" > top/repo/package.json
  printf '{%s"name":"a","version":"1.0.0"}\n' "$PM" > top/repo/packages/a/package.json; mkproj top/repo/frontend frontend; }
setup_ws; lockit top/repo; lockit top/repo/frontend
run "R3a-3 [$MODE] workspaces [packages/*] not matching frontend; frontend has own lockfile" /w/top/repo/frontend yarn add left-pad $FL
setup_ws; lockit top/repo
run "R3a-4 [$MODE] workspaces [packages/*] not matching frontend; frontend has NO lockfile" /w/top/repo/frontend yarn add left-pad $FL
echo "frontend/package.json after: $(tr -d '\n ' < /w/top/repo/frontend/package.json)"
setup_ws; lockit top/repo; lockit top/repo/frontend
run "R3a-5 [$MODE] workspaces [packages/*]; no own lockfile in frontend at start? (frontend has lock created by lockit); run from a member 'a' for contrast" /w/top/repo/packages/a yarn add left-pad $FL
echo "node_modules folders: $(nm | tr '\n' ' ')"

# ---- (b)
DEADRC='registry "http://127.0.0.1:9/"'
if [ $MODE = y1 ]; then
  E="yarn add @hgdead/foo $FL --network-timeout 3000"
  setup; lockit top/repo; lockit top/repo/frontend; echo "$DEADRC" > top/repo/.yarnrc
  run "R3b-1 [y1] .yarnrc 'registry' in folder above project (repo/), frontend own project" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "$DEADRC" > top/.yarnrc
  run "R3b-2 [y1] .yarnrc 'registry' two folders above (top/)" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/.npmrc
  run "R3b-3 [y1] .npmrc scope in folder above project (repo/)" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/.npmrc
  run "R3b-4 [y1] .npmrc scope two folders above (top/)" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/frontend/.npmrc
  run "R3b-5 [y1] control: .npmrc in the project folder" /w/top/repo/frontend $E
  setup_ws; lockit top/repo; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/packages/a/.npmrc
  run "R3b-6 [y1] workspace: .npmrc only in member a; run in member" /w/top/repo/packages/a $E
  setup_ws; lockit top/repo; echo "$DEADRC" > top/repo/packages/a/.yarnrc
  run "R3b-7 [y1] workspace: .yarnrc only in member a; run in member" /w/top/repo/packages/a $E
else
  E="yarn add @hgdead/foo $FL"
  YML='npmScopes:
  hgdead:
    npmRegistryServer: "http://127.0.0.1:9/"'
  setup; lockit top/repo; lockit top/repo/frontend; echo "$YML" > top/repo/.yarnrc.yml
  run "R3b-1 [y4] .yarnrc.yml npmScopes in folder above project (repo/), frontend own project w/ own lockfile" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "$YML" > top/.yarnrc.yml
  run "R3b-2 [y4] .yarnrc.yml npmScopes two folders above (top/)" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "$YML" > top/repo/frontend/.yarnrc.yml
  run "R3b-3 [y4] control: .yarnrc.yml in project folder" /w/top/repo/frontend $E
  setup; lockit top/repo; lockit top/repo/frontend; echo "@hgdead:registry=http://127.0.0.1:9/" > top/repo/.npmrc
  run "R3b-4 [y4] .npmrc scope above (Yarn 4 does not read .npmrc: expected 404/other registry)" /w/top/repo/frontend $E
  setup_ws; lockit top/repo; echo "$YML" > top/repo/packages/a/.yarnrc.yml
  run "R3b-5 [y4] workspace: .yarnrc.yml only in member a; run in member" /w/top/repo/packages/a $E
  setup_ws; lockit top/repo; echo "$YML" > top/repo/packages/a/.yarnrc.yml
  run "R3b-6 [y4] workspace: .yarnrc.yml only in member a; run at root, 'yarn workspace a add'" /w/top/repo yarn workspace a add @hgdead/foo $FL
  setup_ws; lockit top/repo; echo "$YML" > top/repo/.yarnrc.yml
  run "R3b-7 [y4] workspace: .yarnrc.yml at root; run in member" /w/top/repo/packages/a $E
  # (c) plugins
  cat > /tmp/plugin.cjs <<'PL'
module.exports = { name: 'hg-marker', factory: () => { require('fs').appendFileSync('/tmp/markers/plug', 'loaded in ' + process.cwd() + '\n'); return {}; } };
PL
  pl() { rm -f /tmp/markers/plug; }
  setup_ws; lockit top/repo; cp /tmp/plugin.cjs top/repo/packages/a/plugin.cjs; printf 'plugins:\n  - path: ./plugin.cjs\n' > top/repo/packages/a/.yarnrc.yml; pl
  run "R3c-1 [y4] plugins: in member a .yarnrc.yml, command run in member a (left-pad)" /w/top/repo/packages/a yarn add left-pad $FL
  echo "marker: $([ -s /tmp/markers/plug ] && cat /tmp/markers/plug || echo absent)"; pl
  setup_ws; lockit top/repo; cp /tmp/plugin.cjs top/repo/packages/a/plugin.cjs; printf 'plugins:\n  - path: ./plugin.cjs\n' > top/repo/packages/a/.yarnrc.yml; pl
  run "R3c-2 [y4] same plugins: in member a, command run at the root (yarn add left-pad)" /w/top/repo yarn add left-pad $FL
  echo "marker: $([ -s /tmp/markers/plug ] && cat /tmp/markers/plug || echo absent)"; pl
  setup_ws; lockit top/repo; cp /tmp/plugin.cjs top/repo/packages/a/plugin.cjs; printf 'plugins:\n  - path: ./plugin.cjs\n' > top/repo/packages/a/.yarnrc.yml; pl
  run "R3c-3 [y4] same, 'yarn workspace a add left-pad' from the root" /w/top/repo yarn workspace a add left-pad $FL
  echo "marker: $([ -s /tmp/markers/plug ] && cat /tmp/markers/plug || echo absent)"; pl
  setup_ws; lockit top/repo; cp /tmp/plugin.cjs top/repo/plugin.cjs; printf 'plugins:\n  - path: ./plugin.cjs\n' > top/repo/.yarnrc.yml; pl
  run "R3c-4 [y4] control: plugins: in root .yarnrc.yml, command at root" /w/top/repo yarn add left-pad $FL
  echo "marker: $([ -s /tmp/markers/plug ] && cat /tmp/markers/plug || echo absent)"; pl
fi
echo; echo "node_modules/.pnp anywhere at end: $(find /w -name node_modules -o -name '.pnp.*' 2>/dev/null | head -5 | tr '\n' ' ')"
