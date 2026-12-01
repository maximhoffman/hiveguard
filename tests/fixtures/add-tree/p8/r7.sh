. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g npm@11 pnpm@11 bun >/dev/null 2>&1
npm i -g yarn@1.22.22 --prefix /opt/y1 >/dev/null 2>&1
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENABLE_AUTO_PIN=0
mkdir -p /opt/y4; corepack enable --install-directory /opt/y4 >/dev/null 2>&1
export XDG_CACHE_HOME=/xdg/cache XDG_STATE_HOME=/xdg/state XDG_DATA_HOME=/xdg/data
export YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false YARN_CACHE_FOLDER=/ytmp/cache4 YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=/ytmp/global YARN_ENABLE_TELEMETRY=false
echo "node $(node -v) npm $(npm -v) pnpm $(pnpm -v) bun $(bun --version) yarn1 $(/opt/y1/bin/yarn --version)"
S=/pstore
LOCKF() { case $1 in npm) echo package-lock.json;; pnpm) echo pnpm-lock.yaml;; y1|y4) echo yarn.lock;; bun) echo bun.lock;; esac; }
base() { # $1 mgr -> /w/p with ms ^2.0.0 as a dependency and a lockfile
  fresh; mkdir p; cd p
  PM=""; [ $1 = y4 ] && PM='"packageManager":"yarn@4.19.0",'
  printf '{%s"name":"p","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}\n' "$PM" > package.json
  case $1 in
   npm) npm install --package-lock-only --ignore-scripts --no-audit --no-fund >/dev/null 2>&1;;
   pnpm) pnpm install --lockfile-only --ignore-scripts --store-dir $S >/dev/null 2>&1;;
   y1) /opt/y1/bin/yarn install --ignore-scripts --non-interactive --modules-folder /ytmp/m1 --cache-folder /ytmp/c1 >/dev/null 2>&1;;
   y4) touch yarn.lock; PATH=/opt/y4:$PATH yarn install --mode=update-lockfile >/dev/null 2>&1;;
   bun) bun install --lockfile-only --ignore-scripts >/dev/null 2>&1;;
  esac
  cd /w
}
add() { # $1 mgr, rest = spec/flags
  m=$1; shift
  case $m in
   npm) npm install "$@" --package-lock-only --ignore-scripts --no-audit --no-fund;;
   pnpm) pnpm add "$@" --lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $S;;
   y1) /opt/y1/bin/yarn add "$@" --ignore-scripts --non-interactive --modules-folder /ytmp/m1 --cache-folder /ytmp/c1;;
   y4) PATH=/opt/y4:$PATH yarn add "$@" --mode=update-lockfile;;
   bun) bun add "$@" --lockfile-only --ignore-scripts;;
  esac; }
deps() { node -e 'const p=require("/w/p/package.json");console.log(JSON.stringify({dependencies:p.dependencies,devDependencies:p.devDependencies}))'; }
case1() { # mgr label args...
  m=$1; lbl=$2; shift 2
  base $m
  L=$(LOCKF $m); b=$(sha256sum /w/p/$L | cut -c1-12); pb=$(sha256sum /w/p/package.json | cut -c1-12); cp /w/p/$L /tmp/lock.before
  ( cd /w/p; add $m "$@" > /tmp/o.txt 2>&1; echo $? > /tmp/ec )
  a=$(sha256sum /w/p/$L | cut -c1-12); pa=$(sha256sum /w/p/package.json | cut -c1-12)
  printf '%-5s %-34s exit=%s lock %s -> %s (%s)  manifest %s -> %s (%s)\n        deps now: %s\n' "$m" "$lbl" "$(cat /tmp/ec)" "$b" "$a" "$([ $b = $a ] && echo UNCHANGED || echo CHANGED)" "$pb" "$pa" "$([ $pb = $pa ] && echo unchanged || echo changed)" "$(deps)"
  [ $b != $a ] && diff /tmp/lock.before /w/p/$L | head -${DL:-6} | sed 's/^/          diff: /'
  [ -n "$SHOWOUT" ] && tail -4 /tmp/o.txt | sed 's/^/          out: /'
}
for m in npm pnpm y1 y4 bun; do
  hdr "R7 $m: already a dependency (ms ^2.0.0, locked at the newest 2.x)"
  case1 $m "add ms"            ms
  case1 $m "add ms@^2.0.0 (same range)" ms@^2.0.0
  case1 $m "add ms@2.1.3 (satisfies)" ms@2.1.3
  case1 $m "add -D ms@^2.0.0 (to dev)" -D ms@^2.0.0
  case1 $m "add -D ms (to dev, no range)" -D ms
  case1 $m "control: add left-pad" left-pad
done
# yarn4 uses -D too; yarn1 -D ok.

# ---- lockfile switched off
hdr "R7 lockfile switched off (lockfile-only command)"
sw() { # mgr label setupcmd args
  m=$1; lbl=$2; sc=$3; shift 3
  for have in with without; do
    base $m
    [ $have = without ] && rm -f /w/p/$(LOCKF $m)
    cd /w/p; eval "$sc"; cd /w
    L=$(LOCKF $m); b=$( [ -f /w/p/$L ] && sha256sum /w/p/$L | cut -c1-12 || echo none )
    ( cd /w/p; add $m "$@" > /tmp/o.txt 2>&1; echo $? > /tmp/ec )
    a=$( [ -f /w/p/$L ] && sha256sum /w/p/$L | cut -c1-12 || echo none )
    printf '%-5s %-44s [%s lockfile before] exit=%s lock %s -> %s ; deps %s\n' "$m" "$lbl" "$have" "$(cat /tmp/ec)" "$b" "$a" "$(deps)"
    tail -2 /tmp/o.txt | sed 's/^/          out: /'
  done; }
sw npm "package-lock=false in .npmrc; add ms" 'echo "package-lock=false" > .npmrc' ms
sw npm "package-lock=false in .npmrc; add left-pad" 'echo "package-lock=false" > .npmrc' left-pad
sw pnpm "lockfile=false in .npmrc; add ms" 'echo "lockfile=false" > .npmrc' ms
sw pnpm "lockfile: false in pnpm-workspace.yaml; add ms" 'echo "lockfile: false" > pnpm-workspace.yaml' ms
sw pnpm "lockfile: false in pnpm-workspace.yaml; add left-pad" 'echo "lockfile: false" > pnpm-workspace.yaml' left-pad
sw pnpm "env pnpm_config_lockfile=false; add left-pad" 'export pnpm_config_lockfile=false' left-pad
unset pnpm_config_lockfile
sw pnpm "env npm_config_lockfile=false; add left-pad" 'export npm_config_lockfile=false' left-pad
unset npm_config_lockfile
sw bun "bunfig [install.lockfile] save=false; add ms" 'printf "[install.lockfile]\nsave = false\n" > bunfig.toml' ms
sw bun "bunfig [install.lockfile] save=false; add left-pad" 'printf "[install.lockfile]\nsave = false\n" > bunfig.toml' left-pad
sw y1 "yarn 1: .yarnrc 'save-prefix' only (kin: --no-lockfile in rc); add left-pad" 'echo "--install.no-lockfile true" > .yarnrc' left-pad
sw y4 "yarn 4: enableImmutableInstalls true; add left-pad" 'echo "enableImmutableInstalls: true" > .yarnrc.yml' left-pad
