# common helpers (container side)
lk() { # list lockfiles below $1 (not in node_modules), path + sha256 prefix
  ( cd "$1" && find . \( -name node_modules -o -name .git -o -name .venv \) -prune -o -type f \
    \( -name package-lock.json -o -name npm-shrinkwrap.json -o -name pnpm-lock.yaml -o -name yarn.lock -o -name bun.lock -o -name bun.lockb -o -name uv.lock \) -print \
    | sort | while read -r f; do printf '  %s  %s\n' "$f" "$(sha256sum "$f" | cut -c1-12)"; done ) ; }
hdr() { echo; echo "=== $* ==="; }
snap() { echo "lockfiles before:"; lk "$1"; }
after() { echo "lockfiles after:"; lk "$1"; }
fresh() { rm -rf /w; mkdir -p /w; cd /w; }
