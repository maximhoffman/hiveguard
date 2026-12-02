set -u
npm i -g bun@1.4.5 >/dev/null 2>&1
echo "bun $(bun --version)"
export BUN_INSTALL_CACHE_DIR=/bc
case_() { # label, env-file-content, extra-file-name, extra-file-content
  label=$1
  d=/t/s5-$label; rm -rf $d; mkdir -p $d/real $d/copy
  for side in real copy; do echo '{"name":"p","version":"1.0.0"}' > $d/$side/package.json; done
  printf '%s\n' "$2" > $d/real/.env
  if [ -n "$3" ]; then for side in real copy; do printf '%s\n' "$4" > $d/$side/$3; done; fi
  echo "=== $label  (.env: $2 ; extra $3: $4)"
  for side in real copy; do
    cd $d/$side
    env -u BUN_CONFIG_REGISTRY -u NPM_CONFIG_REGISTRY bun add left-pad --lockfile-only --ignore-scripts >out.txt 2>&1; echo "-- $side exit $?  files: $(ls -A | tr '\n' ' ')"
    grep -v '^$' out.txt | head -6
  done
}
case_ bunreg   'BUN_CONFIG_REGISTRY=http://127.0.0.1:9/' "" ""
case_ npmreg   'NPM_CONFIG_REGISTRY=http://127.0.0.1:9/' "" ""
case_ lowreg   'npm_config_registry=http://127.0.0.1:9/' "" ""
case_ expand   'HGREG=http://127.0.0.1:9/' bunfig.toml '[install]
registry = "$HGREG"'
case_ npmrcexp 'HGREG=http://127.0.0.1:9/' .npmrc 'registry=${HGREG}'
case_ token    'NPM_CONFIG_TOKEN=abc' "" ""
echo "=== control: process env var (not .env) is read"
d=/t/s5-ctl; rm -rf $d; mkdir -p $d; cd $d; echo '{"name":"p","version":"1.0.0"}' > package.json
BUN_CONFIG_REGISTRY=http://127.0.0.1:9/ bun add left-pad --lockfile-only --ignore-scripts 2>&1 | grep -v '^$' | head -4
