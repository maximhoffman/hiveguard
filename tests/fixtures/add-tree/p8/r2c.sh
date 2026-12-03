. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g pnpm@11 >/dev/null 2>&1
export XDG_CACHE_HOME=/xdg/cache XDG_STATE_HOME=/xdg/state XDG_DATA_HOME=/xdg/data
pnpm --version >/dev/null 2>&1
echo "node $(node -v) pnpm $(pnpm -v)"
S=/pstore
FR="--fetch-retries=0"
FL="--lockfile-only --ignore-scripts --ignore-pnpmfile --store-dir $S"
FL2="--lockfile-only --ignore-scripts --store-dir $S"
run() { l=$1; d=$2; shift 2
  hdr "$l"; snap /w/top
  ( cd "$d" && echo "cwd: ${d#/w/}  cmd: $*"; "$@" ; echo "exit: $?" ) 2>&1 | sed 's/^/  /' | head -16
  after /w/top; }
lockit() { ( cd /w/$1 && pnpm install --lockfile-only --ignore-scripts --store-dir $S >/dev/null 2>&1 ); }
mkproj() { mkdir -p "$1"; printf '{"name":"%s","version":"1.0.0","dependencies":{"ms":"2.0.0"}}\n' "$2" > "$1/package.json"; }

# ---- (c) scoped registry above workspace root
DEAD='@hgdead:registry=http://127.0.0.1:9/'
E="pnpm add @hgdead/foo $FL $FR"
setup_c() { fresh; mkdir top; mkproj top/ws ws; mkdir -p top/ws/packages/a; printf '{"name":"a","version":"1.0.0"}\n' > top/ws/packages/a/package.json
  printf 'packages:\n  - "packages/*"\n' > top/ws/pnpm-workspace.yaml; lockit top/ws; }
setup_c; echo "$DEAD" > top/ws/.npmrc
run "R2c-3 control: .npmrc at workspace root; run in member" /w/top/ws/packages/a $E
setup_c; echo "$DEAD" > top/ws/packages/a/.npmrc
run "R2c-4 .npmrc only in member packages/a; run in member" /w/top/ws/packages/a $E
setup_c; mkdir -p top/ws/other; printf '{"name":"other","version":"1.0.0"}\n' > top/ws/other/package.json; echo "$DEAD" > top/ws/.npmrc
run "R2c-5 .npmrc at the workspace root; run in non-member other/ below it" /w/top/ws/other $E
setup_c; echo "$DEAD" > top/.npmrc; mkdir -p top/ws/other; printf '{"name":"other","version":"1.0.0"}\n' > top/ws/other/package.json
run "R2c-6 .npmrc in folder above the workspace root; run in non-member other/" /w/top/ws/other $E
setup_c; printf 'packages:\n  - "packages/*"\nregistries:\n  "@hgdead": "http://127.0.0.1:9/"\n' > top/ws/pnpm-workspace.yaml
run "R2c-7 scope set in pnpm-workspace.yaml 'registries:' (pnpm 11 settings file); run in member" /w/top/ws/packages/a $E
setup_c; printf 'packages:\n  - "packages/*"\n' > top/ws/pnpm-workspace.yaml; echo "$DEAD" > top/ws/packages/a/.npmrc
run "R2c-8 .npmrc only in member; run at the workspace root" /w/top/ws $E

# ---- extra (b): pnpm 11 user-level config.yaml; pnpm 10 .npmrc routes
mkdir -p /tmp/markers
setup_b() { fresh; mkdir top; mkproj top/p p; mkdir -p top/p/hooks
  cat > top/p/hooks/pf.cjs <<'PF'
module.exports = { hooks: { readPackage(pkg) { require('fs').appendFileSync(process.env.PF_MARK || '/tmp/markers/unnamed', 'ran ' + pkg.name + '\n'); return pkg; } } };
PF
}
export PF_MARK=/tmp/markers/m
for mode in without with; do
  if [ $mode = with ]; then F="$FL"; else F="$FL2"; fi
  for kv in "pnpmfile: /w/top/p/hooks/pf.cjs" "globalPnpmfile: /w/top/p/hooks/pf.cjs"; do
    setup_b; rm -f /tmp/markers/m
    export XDG_CONFIG_HOME=/xdgc; mkdir -p /xdgc/pnpm; echo "$kv" > /xdgc/pnpm/config.yaml
    hdr "R2b-user-config.yaml [$kv] [$mode --ignore-pnpmfile]  (pnpm $(pnpm -v))"
    ( cd /w/top/p; pnpm config list 2>&1 | grep -i pnpmfile | sed 's/^/  config list: /'
      pnpm add left-pad $F >/tmp/o.txt 2>&1; echo "  exit: $?"; )
    if [ -s /tmp/markers/m ]; then echo "  MARKER: present"; else echo "  MARKER: absent"; fi
    rm -rf /xdgc; unset XDG_CONFIG_HOME
  done
done
npm i -g pnpm@10 >/dev/null 2>&1; echo "pnpm now $(pnpm -v)"
for mode in without with; do
  if [ $mode = with ]; then F="$FL"; else F="$FL2"; fi
  for lbl in "project .npmrc pnpmfile=hooks/pf.cjs" "project .npmrc global-pnpmfile" "user .npmrc global-pnpmfile" "workspace.yaml pnpmfile"; do
    setup_b; rm -f /tmp/markers/m /root/.npmrc
    case "$lbl" in
      "project .npmrc pnpmfile=hooks/pf.cjs") echo "pnpmfile=hooks/pf.cjs" > top/p/.npmrc;;
      "project .npmrc global-pnpmfile") echo "global-pnpmfile=/w/top/p/hooks/pf.cjs" > top/p/.npmrc;;
      "user .npmrc global-pnpmfile") echo "global-pnpmfile=/w/top/p/hooks/pf.cjs" > /root/.npmrc;;
      "workspace.yaml pnpmfile") echo "pnpmfile: hooks/pf.cjs" > top/p/pnpm-workspace.yaml;;
    esac
    hdr "R2b-pnpm10 [$lbl] [$mode --ignore-pnpmfile]"
    ( cd /w/top/p; pnpm config list 2>&1 | grep -i pnpmfile | sed 's/^/  config list: /'; pnpm add left-pad $F >/tmp/o.txt 2>&1; echo "  exit: $?"; tail -2 /tmp/o.txt | sed 's/^/  /' )
    if [ -s /tmp/markers/m ]; then echo "  MARKER: present"; else echo "  MARKER: absent"; fi
    rm -f /root/.npmrc
  done
done
