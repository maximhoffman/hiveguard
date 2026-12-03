. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g npm@11 pnpm@11 bun >/dev/null 2>&1
export XDG_CACHE_HOME=/xdg/cache XDG_STATE_HOME=/xdg/state XDG_DATA_HOME=/xdg/data
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENABLE_AUTO_PIN=0
export YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false YARN_CACHE_FOLDER=/ytmp/cache YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=/ytmp/global YARN_ENABLE_TELEMETRY=false
echo "node $(node -v) npm $(npm -v) pnpm $(pnpm -v) bun $(bun --version)"
# layout: ws/ with workspaces packages/*; packages/c real; packages/m = symlink to dir OUTSIDE ws; packages/n/package.json = symlink to a file OUTSIDE ws
build() { # $1 = packageManager field or empty
  fresh; mkdir -p outside/m ws/packages/c ws/packages/n
  PM=""; [ -n "$1" ] && PM="\"packageManager\":\"$1\","
  printf '{%s"name":"ws","version":"1.0.0","private":true,"workspaces":["packages/*"]}\n' "$PM" > ws/package.json
  printf '{"name":"c","version":"1.0.0"}\n' > ws/packages/c/package.json
  printf '{"name":"m","version":"1.0.0"}\n' > outside/m/package.json
  ln -s ../../outside/m ws/packages/m
  printf '{"name":"n","version":"1.0.0"}\n' > outside/n.json
  ln -s ../../../outside/n.json ws/packages/n/package.json
  printf 'packages:\n  - "packages/*"\n' > ws/pnpm-workspace.yaml
}
report() { # lockfile
  for nme in c m n; do printf '    member %s in lockfile: %s\n' $nme "$(grep -c "\"$nme\"\|packages/$nme\|^  $nme@\|\"$nme@workspace\|$nme@workspace" "$1")"; done; }
echo "layout: ws/packages/c real dir; ws/packages/m -> ../../outside/m (symlink to dir outside ws); ws/packages/n/package.json -> outside/n.json (symlinked manifest)"
build ""; ( cd ws && ls -l packages | sed 's/^/  /'; ls -l packages/n | sed 's/^/  /' )

hdr "R6 npm: npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund (at ws root)"
build ""; ( cd ws && npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund 2>&1 | tail -3; echo "exit: ${PIPESTATUS[0]}"; lk . ; grep -n '"packages/\|"name": "[cmn]"\|"link"\|"resolved": "\.\.\|node_modules/[cmn]"' package-lock.json | head -20 )
hdr "R6 npm: same, run in member c"
build ""; ( cd ws/packages/c && npm install left-pad --package-lock-only --ignore-scripts --no-audit --no-fund 2>&1 | tail -2; echo "exit: ${PIPESTATUS[0]}"; grep -c '"packages/m"\|"packages/n"\|"packages/c"' /w/ws/package-lock.json; grep -n 'packages/\|node_modules/[cmn]"' /w/ws/package-lock.json | head -12 )

hdr "R6 pnpm: pnpm add left-pad -w --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir"
build ""; ( cd ws && pnpm add left-pad -w --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir /pstore 2>&1 | tail -3; echo "exit: ${PIPESTATUS[0]}"; lk .; sed -n '/^importers:/,/^packages:/p' pnpm-lock.yaml | grep -v "^$" | head -30 )

hdr "R6 bun: bun add left-pad --lockfile-only --ignore-scripts"
build ""; ( cd ws && bun add left-pad --lockfile-only --ignore-scripts 2>&1 | tail -3; echo "exit: ${PIPESTATUS[0]}"; lk .; grep -n '"packages/\|"workspaces"' bun.lock | head -10 )

hdr "R6 yarn 4: yarn add left-pad --mode=update-lockfile (at ws root)"
corepack enable >/dev/null 2>&1
build "yarn@4.19.0"; for d in ws ws/packages/c outside/m; do :; done
( cd ws && touch yarn.lock && sed -i 's/"name":"c"/"name":"c"/' packages/c/package.json; yarn add left-pad --mode=update-lockfile 2>&1 | grep -v "^$" | tail -4; echo "exit: ${PIPESTATUS[0]}"; lk .; grep -n '^"[cmn]@\|workspace:' yarn.lock | head )
