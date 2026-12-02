set -u
MODE=$1
echo "composer image run mode=$MODE"; composer --version 2>/dev/null | head -1; echo "svn: $(command -v svn || echo none) $(svn --version --quiet 2>&1 | head -1)"
rm -rf $HOME/.subversion; echo "(removed the ~/.subversion baked into the image, inside this throwaway container)"
echo "HOME=$HOME  ~/.subversion before: $(ls -A $HOME/.subversion 2>&1 | tr '\n' ' ')"
T=/tmp/c2; rm -rf $T; mkdir -p $T/proj $T/nosvn
printf '#!/bin/sh\nexit 127\n' > $T/nosvn/svn; chmod +x $T/nosvn/svn
echo '{"name":"p/p","require":{"monolog/monolog":"^2.0"}}' > $T/proj/composer.json
snap() { (cd "$1" 2>/dev/null && find . -type f -exec sha256sum {} \; | sort -k2 | cut -c1-12,65-); }
case $MODE in
  nosvn-binary) rm -f "$(command -v svn)"; echo "svn after removal: $(command -v svn || echo none)";;
  premade) mkdir -p $HOME/.subversion; echo "# user's own" > $HOME/.subversion/config; echo "premade-auth" > $HOME/.subversion/servers; snap $HOME/.subversion > $T/before.txt; echo "-- before:"; cat $T/before.txt;;
esac
cd $T/proj
if [ "$MODE" = hidden ]; then export PATH=$T/nosvn:$PATH; echo "first svn on PATH: $(command -v svn)"; fi
env -u COMPOSER COMPOSER_HOME=$T/home COMPOSER_CACHE_DIR=$T/cache \
  composer require --no-install --no-scripts --no-plugins --no-interaction psr/log >$T/out.txt 2>&1; echo "composer exit $?"
tail -6 $T/out.txt
echo "lock: $(sha256sum composer.lock 2>&1 | cut -c1-12)  files: $(ls -A | tr '\n' ' ')"
echo "~/.subversion after: $(ls -A $HOME/.subversion 2>&1 | tr '\n' ' ')"
if [ "$MODE" = premade ]; then snap $HOME/.subversion > $T/after.txt; echo "-- after:"; cat $T/after.txt; diff $T/before.txt $T/after.txt && echo "premade folder: IDENTICAL"; fi
