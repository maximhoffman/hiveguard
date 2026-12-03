. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g pnpm@11 >/dev/null 2>&1
export XDG_CACHE_HOME=/xdg/cache XDG_STATE_HOME=/xdg/state XDG_DATA_HOME=/xdg/data
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENABLE_AUTO_PIN=0
S=/pstore
DEAD='@hgdead:registry=http://127.0.0.1:9/'
echo "node $(node -v) npm $(npm -v) pnpm $(pnpm -v)"
mk() { mkdir -p "$1"; printf '{"name":"%s","version":"1.0.0","dependencies":{"ms":"2.0.0"}}\n' "$2" > "$1/package.json"; }

hdr "R10-1 npm: workspace root has workspaces [packages/*] (not matching frontend) AND an .npmrc with the dead scope; run in frontend (own lockfile)"
fresh; mkdir -p top/repo/packages/a; mk top/repo repo; mk top/repo/frontend frontend; mk top/repo/packages/a a
( cd top/repo && node -e 'const f=require("fs"),p=JSON.parse(f.readFileSync("package.json"));p.workspaces=["packages/*"];f.writeFileSync("package.json",JSON.stringify(p))' )
echo "$DEAD" > top/repo/.npmrc
( cd top/repo/frontend && npm install --package-lock-only --ignore-scripts --no-audit --no-fund >/dev/null 2>&1 )
snap /w/top
( cd top/repo/frontend && npm install @hgdead/foo --package-lock-only --ignore-scripts --no-audit --no-fund 2>&1 | grep -m3 "npm error \(code\|404 Not\|FetchError\)"; echo "exit: ${PIPESTATUS[0]}" )

hdr "R10-2 pnpm 11: pnpm-workspace.yaml (packages: packages/*) with 'registries' dead scope; run in non-member other/ (own package.json)"
fresh; mkdir -p top/ws/packages/a; mk top/ws ws; mk top/ws/packages/a a; mk top/ws/other other
printf 'packages:\n  - "packages/*"\nregistries:\n  "@hgdead": "http://127.0.0.1:9/"\n' > top/ws/pnpm-workspace.yaml
( cd top/ws && pnpm install --lockfile-only --ignore-scripts --store-dir $S >/dev/null 2>&1 )
snap /w/top
( cd top/ws/other && pnpm add @hgdead/foo --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $S --fetch-retries=0 2>&1 | grep -m3 "ERR_PNPM"; echo "exit: ${PIPESTATUS[0]}" )
after /w/top

hdr "R10-3 pnpm 11: same, but ordinary nested folder with .npmrc at the ws root (control repeat of R2c-5, with lockfile listing)"
echo "$DEAD" > top/ws/.npmrc; printf 'packages:\n  - "packages/*"\n' > top/ws/pnpm-workspace.yaml
( cd top/ws/other && pnpm add @hgdead/foo --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $S --fetch-retries=0 2>&1 | grep -m3 "ERR_PNPM"; echo "exit: ${PIPESTATUS[0]}" )

hdr "R10-4 Yarn 4: workspace root .yarnrc.yml (npmScopes dead) with workspaces [packages/*]; frontend NOT a member but has its own empty yarn.lock; run in frontend"
fresh; corepack enable >/dev/null 2>&1
export YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false YARN_CACHE_FOLDER=/ytmp/c4 YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=/ytmp/g4 YARN_ENABLE_TELEMETRY=false
mkdir -p top/repo/packages/a top/repo/frontend
printf '{"packageManager":"yarn@4.19.0","name":"repo","version":"1.0.0","private":true,"workspaces":["packages/*"]}\n' > top/repo/package.json
printf '{"name":"a","version":"1.0.0"}\n' > top/repo/packages/a/package.json
printf '{"packageManager":"yarn@4.19.0","name":"frontend","version":"1.0.0"}\n' > top/repo/frontend/package.json
printf 'npmScopes:\n  hgdead:\n    npmRegistryServer: "http://127.0.0.1:9/"\nunsafeHttpWhitelist:\n  - "127.0.0.1"\n' > top/repo/.yarnrc.yml
touch top/repo/yarn.lock top/repo/frontend/yarn.lock
snap /w/top
( cd top/repo/frontend && yarn add @hgdead/foo --mode=update-lockfile 2>&1 | grep -m4 "YN00\(35\|81\|27\)\|ECONN\|Request URL"; echo "exit: ${PIPESTATUS[0]}" )
