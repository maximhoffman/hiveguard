. /work/scripts/lib.sh
export HOME=/root
pip install -q uv >/dev/null 2>&1
echo "$(uv --version)"
export UV_CACHE_DIR=/ucache UV_PYTHON_DOWNLOADS=never UV_NO_PROGRESS=1 UV_HTTP_RETRIES=0
FL="--no-sync --no-build"
BS=$(printf '\134')   # one backslash character, built at run time
U=u; UU=U
PRJ() { mkdir -p "$1"; printf '[project]\nname = "%s"\nversion = "0.1.0"\nrequires-python = ">=3.9"\ndependencies = [%s]\n' "$2" "$3" > "$1/pyproject.toml"; }
for esc in "d${BS}${U}0079namic" "dyn${BS}${U}0061mic" "${BS}${U}0064ynamic" "d${BS}${UU}00000079namic" "d${BS}x79namic" "dynamic"; do
  hdr "R5e (second run, escapes built at run time) key \"$esc\" = [\"dependencies\"] in a path dependency's [project]; uv add --no-sync --no-build"
  fresh; mkdir top; PRJ top/main main '"dep"'; printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml
  mkdir -p top/dep; printf '[project]\nname="dep"\nversion="0.1"\nrequires-python=">=3.9"\n"%s" = ["dependencies"]\n' "$esc" > top/dep/pyproject.toml
  echo "  file line: $(grep -n 'dependencies"\]' top/dep/pyproject.toml)"
  ( cd top/main; uv add idna $FL 2>&1 | grep -v "Using CPython" | head -5 | sed 's/^/  | /'; echo "  exit: ${PIPESTATUS[0]}" )
done
