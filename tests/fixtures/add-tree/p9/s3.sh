set -u
PV=${1:-11.29.0}
npm i -g pnpm@$PV >/dev/null 2>&1
echo "pnpm $(pnpm --version) node $(node --version)"
node /w/reg.js & sleep 1
export XDG_CACHE_HOME=/x/cache XDG_STATE_HOME=/x/state XDG_DATA_HOME=/x/data
run() { # label, yaml-body, extra-flag
  label=$1; body=$2; extra=$3
  d=/t/s3-$label; rm -rf $d /tmp/markers /x; mkdir -p $d; cd $d
  echo '{"name":"p","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}' > package.json
  printf '%s\n' "registry: http://127.0.0.1:4873/" "$body" > pnpm-workspace.yaml
  echo "=== $label  ($extra)"; cat pnpm-workspace.yaml
  pnpm add left-pad --lockfile-only --ignore-scripts $extra --store-dir /pstore-$label >out.txt 2>&1; echo "exit $?"
  head -12 out.txt
  echo "-- markers:"; ls /tmp/markers 2>/dev/null && cat /tmp/markers/* ; echo "-- (end markers)"
  echo "-- copy files: $(ls -A | tr '\n' ' ')"; ls -A node_modules node_modules/.pnpm-config 2>/dev/null | tr '\n' ' '; echo
  grep -n "p9\|plugin-p9" pnpm-lock.yaml | head -5
  grep -c . /tmp/reg.log; grep -E "p9" /tmp/reg.log | sort | uniq -c; : > /tmp/reg.log
}
A='configDependencies:
  pnpm-plugin-p9probe: "1.0.0"'
B='configDependencies:
  p9hooks: "1.0.0"
pnpmfile: node_modules/.pnpm-config/p9hooks/pnpmfile.cjs'
run A-ignore "$A" --ignore-pnpmfile
run A-noignore "$A" ""
run B-ignore "$B" --ignore-pnpmfile
run B-noignore "$B" ""
