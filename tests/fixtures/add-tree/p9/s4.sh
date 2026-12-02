set -u
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
echo "node $(node --version) corepack $(corepack --version)"
corepack enable; echo "corepack enable exit $?"
mkdir -p $HOME/work/app $HOME/work/solo
echo '{"name":"above","packageManager":"pnpm@9.15.0"}' > $HOME/work/package.json
echo '{"name":"app","version":"1.0.0"}' > $HOME/work/app/package.json
echo "--- control: in ~/work (manifest with packageManager)"; cd $HOME/work; pnpm --version; echo "exit $?"
echo "--- in ~/work/app (own manifest, no packageManager field, one above has it)"; cd $HOME/work/app; pnpm --version; echo "exit $?"
echo "--- in ~/work/app/src (no manifest), one more level"; mkdir -p src; cd src; pnpm --version; echo "exit $?"
echo "--- app manifest with an own workspaces-less packageManager pnpm@8.15.9 (control, nearest wins?)"
echo '{"name":"app","version":"1.0.0","packageManager":"pnpm@8.15.9"}' > $HOME/work/app/package.json; cd $HOME/work/app; pnpm --version; echo "exit $?"
echo "--- with above manifest declaring a pnpm workspace (pnpm-workspace.yaml above, app a member)"
echo '{"name":"app","version":"1.0.0"}' > $HOME/work/app/package.json
printf 'packages:\n  - app\n' > $HOME/work/pnpm-workspace.yaml
cd $HOME/work/app; pnpm --version; echo "exit $?"
echo "--- COREPACK_ENABLE_STRICT=0"; rm $HOME/work/pnpm-workspace.yaml; cd $HOME/work/app; COREPACK_ENABLE_STRICT=0 pnpm --version; echo "exit $?"
echo "--- npm command in app (above says pnpm) with corepack enabled"; npm --version; echo "exit $?"
echo "--- yarn command in app (above says pnpm)"; yarn --version 2>&1 | head -3; echo "exit $?"
