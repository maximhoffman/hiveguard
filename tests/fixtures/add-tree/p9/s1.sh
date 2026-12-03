set -u
npm i -g bun@1.4.5 pnpm@11.29.0 >/dev/null 2>&1
echo "bun $(bun --version) pnpm $(pnpm --version) yarn $(yarn --version) node $(node --version)"
for k in npm yarn pnpm; do
  echo "=== lock source: $k"
  d=/t/$k; rm -rf $d; mkdir -p $d/real $d/copy; cd $d/real
  echo '{"name":"p","version":"1.0.0","dependencies":{"ms":"2.0.0"}}' > package.json
  case $k in
   npm) npm install --package-lock-only --ignore-scripts --no-audit --no-fund >/dev/null 2>&1;;
   yarn) yarn install --ignore-scripts --non-interactive >/dev/null 2>&1; rm -rf node_modules;;
   pnpm) XDG_CACHE_HOME=/x/c XDG_STATE_HOME=/x/s pnpm install --lockfile-only --ignore-scripts --store-dir /pstore >/dev/null 2>&1;;
  esac
  echo '{"name":"p","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}' > package.json
  if [ $k = yarn ]; then sed -i "s/^ms@2.0.0:/ms@^2.0.0:/" yarn.lock; fi
  if [ $k = npm ]; then sed -i 's/"ms": "2.0.0"/"ms": "^2.0.0"/' package-lock.json; fi
  echo "-- real layout files: $(ls | tr '\n' ' ')"
  echo "-- pinned ms in source lockfile:"; grep -h -E 'ms@|"node_modules/ms"|^  ms:|/ms@|version "2' package-lock.json yarn.lock pnpm-lock.yaml 2>/dev/null | head -6
  cp package.json $d/copy/
  for side in real copy; do
    cd $d/$side
    BUN_INSTALL_CACHE_DIR=/bc bun add left-pad --lockfile-only --ignore-scripts >$d/$side.out 2>&1; echo "bun $side exit $?"
    head -8 $d/$side.out
    echo "-- $side files: $(ls | tr '\n' ' ')"
    grep -E '"ms"|"ms@' bun.lock | head -4
  done
done
