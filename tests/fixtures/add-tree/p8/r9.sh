. /work/scripts/lib.sh
export HOME=/root npm_config_update_notifier=false
npm i -g yarn@1.22.22 --prefix /opt/y1 >/dev/null 2>&1
mkdir -p /opt/y4; export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 COREPACK_ENABLE_AUTO_PIN=0; corepack enable --install-directory /opt/y4 >/dev/null 2>&1
export YARN_ENABLE_SCRIPTS=false YARN_ENABLE_IMMUTABLE_INSTALLS=false YARN_ENABLE_GLOBAL_CACHE=false YARN_CACHE_FOLDER=/ytmp/cache4 YARN_ENABLE_MIRROR=false YARN_GLOBAL_FOLDER=/ytmp/global YARN_ENABLE_TELEMETRY=false
hdr "R7 yarn 4: add -D ms@^2.0.0 where ms is already in dependencies: message"
fresh; mkdir p; cd p; printf '{"packageManager":"yarn@4.19.0","name":"p","version":"1.0.0","dependencies":{"ms":"^2.0.0"}}\n' > package.json; touch yarn.lock
PATH=/opt/y4:$PATH yarn install --mode=update-lockfile >/dev/null 2>&1
PATH=/opt/y4:$PATH yarn add -D ms@^2.0.0 --mode=update-lockfile 2>&1 | grep -v "^$" | head -6 | cut -c1-220; echo "exit: ${PIPESTATUS[0]}"
hdr "R3b control: Yarn 1, scope @hgdead, no rc anywhere (first lines of error)"
fresh; mkdir -p top/repo/frontend; printf '{"name":"frontend","version":"1.0.0"}\n' > top/repo/frontend/package.json
( cd top/repo/frontend && /opt/y1/bin/yarn add @hgdead/foo --ignore-scripts --non-interactive --modules-folder /ytmp/m --cache-folder /ytmp/c --network-timeout 3000 2>&1 | grep -v warning | head -6 | cut -c1-200; echo "exit: ${PIPESTATUS[0]}" )
hdr "R3b control 2: Yarn 1, .yarnrc in the project folder itself pointing at the dead registry"
echo 'registry "http://127.0.0.1:9/"' > top/repo/frontend/.yarnrc
( cd top/repo/frontend && /opt/y1/bin/yarn add @hgdead/foo --ignore-scripts --non-interactive --modules-folder /ytmp/m --cache-folder /ytmp/c --network-timeout 3000 2>&1 | grep -v warning | head -5 | cut -c1-200; echo "exit: ${PIPESTATUS[0]}" )
