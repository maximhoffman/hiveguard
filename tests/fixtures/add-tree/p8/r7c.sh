export HOME=/root COMPOSER_HOME=/tmp/chome COMPOSER_NO_INTERACTION=1
mkdir -p /tmp/chome
echo "$(composer --version 2>&1 | head -1)"
FL="--no-install --no-scripts --no-plugins --no-interaction"
base() { rm -rf /w; mkdir -p /w/p; cd /w/p; printf '{"name":"a/b","require":{"psr/log":"^3.0"}}\n' > composer.json
  [ -n "$1" ] && printf '{"name":"a/b","require":{"psr/log":"^3.0"},"config":{"lock":false}}\n' > composer.json
  composer update $FL >/dev/null 2>&1; }
c7() { lbl=$1; sw=$2; shift 2; base "$sw"; b=$( [ -f composer.lock ] && sha256sum composer.lock | cut -c1-12 || echo none); pb=$(sha256sum composer.json | cut -c1-12); cp composer.json /tmp/cj.before; [ -f composer.lock ] && cp composer.lock /tmp/cl.before
  composer require "$@" $FL > /tmp/o.txt 2>&1; ec=$?; a=$( [ -f composer.lock ] && sha256sum composer.lock | cut -c1-12 || echo none); pa=$(sha256sum composer.json | cut -c1-12)
  printf '%-44s exit=%s lock %s -> %s (%s)  manifest %s\n' "$lbl" "$ec" "$b" "$a" "$([ "$b" = "$a" ] && echo UNCHANGED || echo CHANGED)" "$([ $pb = $pa ] && echo unchanged || echo changed)"
  diff /tmp/cj.before composer.json | sed 's/^/        manifest diff: /' | head -6; tail -3 /tmp/o.txt | sed 's/^/        out: /'; }
echo "=== R7 composer"
c7 "require psr/log (already ^3.0)" "" psr/log
c7 "require psr/log:^3.0 (same constraint)" "" "psr/log:^3.0"
c7 "require psr/log:3.0.2 (satisfies)" "" "psr/log:3.0.2"
c7 "require --dev psr/log:^3.0 (to dev)" "" --dev "psr/log:^3.0"
c7 "require --dev psr/log (to dev, no constraint)" "" --dev psr/log
c7 "control: require psr/container" "" psr/container
echo "=== R7 composer: config.lock=false in composer.json (no lockfile before)"
c7 "lock=false: require psr/log" lockoff psr/log
c7 "lock=false: require psr/container" lockoff psr/container
