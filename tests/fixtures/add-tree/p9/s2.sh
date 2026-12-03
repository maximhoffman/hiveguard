set -u
echo "npm $(npm --version) node $(node --version)"
export npm_config_cache=/npmcache
d=/t/s2; rm -rf $d; mkdir -p $d/real $d/copy; cd $d/real
echo '{"name":"p","version":"1.0.0","dependencies":{"ms":"2.0.0"}}' > package.json
npm install --ignore-scripts --no-audit --no-fund >/dev/null 2>&1
echo '{"name":"p","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}' > package.json
rm -f package-lock.json
echo "-- real layout before: $(ls -A | tr '\n' ' ')"; echo "installed ms: $(node -p "require('./node_modules/ms/package.json').version")"
ls -A node_modules | tr '\n' ' '; echo
cp package.json $d/copy/
for side in real copy; do
  cd $d/$side
  npm install --package-lock-only --ignore-scripts --no-audit --no-fund left-pad >$d/$side.out 2>&1; echo "npm $side exit $?"
  cat $d/$side.out | head -5
  echo "-- $side files: $(ls -A | tr '\n' ' ')"
  grep -A1 '"node_modules/ms"' package-lock.json
  echo "   package.json: $(tr -d '\n ' < package.json)"
done
echo "=== variant: hidden lockfile removed from real node_modules"
cd $d/real; rm -f package-lock.json; rm -f node_modules/.package-lock.json
npm install --package-lock-only --ignore-scripts --no-audit --no-fund left-pad >/dev/null 2>&1; echo "exit $?"
grep -A1 '"node_modules/ms"' package-lock.json
