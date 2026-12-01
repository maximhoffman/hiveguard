. /work/scripts/lib.sh
export HOME=/root
pip install -q uv >/dev/null 2>&1
echo "$(uv --version) ; $(python --version)"
export UV_CACHE_DIR=/ucache UV_PYTHON_DOWNLOADS=never UV_NO_PROGRESS=1 UV_HTTP_RETRIES=0
mkdir -p /tmp/markers
FL="--no-sync --no-build"
run() { l=$1; d=$2; shift 2
  hdr "$l"; snap /w/top
  ( cd "$d" && echo "cwd: ${d#/w/}  cmd: $*"; "$@" ; echo "exit: $?" ) 2>&1 | sed 's/^/  /' | head -${HM:-12}
  after /w/top; }
lock() { ( cd /w/$1 && uv lock >/dev/null 2>&1 ); }
PRJ() { # dir name deps
  mkdir -p "$1"; printf '[project]\nname = "%s"\nversion = "0.1.0"\nrequires-python = ">=3.9"\ndependencies = [%s]\n' "$2" "$3" > "$1/pyproject.toml"; }

# ---- (a)
fresh; mkdir top; PRJ top/proj proj '"six"'; mkdir -p top/proj/src; lock top/proj
run "R5a-1 from proj/src (no pyproject.toml there)" /w/top/proj/src uv add idna $FL
echo "proj/pyproject.toml deps: $(grep -A2 dependencies /w/top/proj/pyproject.toml | tr -d '\n')"; ls -A /w/top/proj/src | sed 's/^/  src has: /'

# ---- (b)
setup_b() { fresh; mkdir top; mkdir -p top/repo; printf '[tool.ruff]\nline-length = 100\n' > top/repo/pyproject.toml; PRJ top/repo/svc svc '"six"'; mkdir -p top/repo/libs/x; PRJ top/repo/libs/x x ''; }
setup_b; lock top/repo/svc
run "R5b-1 repo/pyproject.toml only [tool.ruff]; run in svc (own uv.lock)" /w/top/repo/svc uv add idna $FL
setup_b
run "R5b-2 same, svc has NO uv.lock" /w/top/repo/svc uv add idna $FL
setup_b; printf '[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> top/repo/pyproject.toml; lock top/repo/svc
run "R5b-3 repo/pyproject.toml workspace members [libs/*] (not matching svc); svc own uv.lock" /w/top/repo/svc uv add idna $FL
setup_b; printf '[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> top/repo/pyproject.toml
run "R5b-4 same, svc NO own uv.lock" /w/top/repo/svc uv add idna $FL
setup_b; printf '[tool.uv.workspace]\nmembers = ["svc"]\n' >> top/repo/pyproject.toml; lock top/repo
run "R5b-5 repo workspace members [svc] (listed); run in svc" /w/top/repo/svc uv add idna $FL
setup_b; printf '[tool.uv.workspace]\nmembers = ["*", "libs/*"]\nexclude = ["svc"]\n' >> top/repo/pyproject.toml; lock top/repo/svc
run "R5b-6 repo workspace members [*,libs/*] exclude [svc]; svc own uv.lock" /w/top/repo/svc uv add idna $FL
setup_b; printf '[tool.uv.workspace]\nmembers = ["*", "libs/*"]\nexclude = ["svc"]\n' >> top/repo/pyproject.toml
run "R5b-7 same, svc NO own uv.lock" /w/top/repo/svc uv add idna $FL
setup_b; printf '[project]\nname="top"\nversion="0.0.0"\nrequires-python=">=3.9"\n[tool.uv.workspace]\nmembers = ["svc"]\n' > top/repo/pyproject.toml; lock top/repo
run "R5b-8 workspace root with its own [project]; members [svc]; run in svc" /w/top/repo/svc uv add idna $FL

# ---- (c) settings above
DEADIDX='[[index]]
name = "dead"
url = "http://127.0.0.1:9/simple/"
default = true'
setup_c() { fresh; mkdir top; mkdir -p top/repo; PRJ top/repo/svc svc '"six"'; }
setup_c; printf '%s\n' "$DEADIDX" > top/repo/uv.toml
run "R5c-1 uv.toml (dead default index) in repo/, folder above svc; svc is own project" /w/top/repo/svc uv add idna $FL
setup_c; printf '%s\n' "$DEADIDX" > top/uv.toml
run "R5c-2 uv.toml two folders above" /w/top/repo/svc uv add idna $FL
setup_c; printf '%s\n' "$DEADIDX" > top/repo/svc/uv.toml
run "R5c-3 control: uv.toml in svc itself" /w/top/repo/svc uv add idna $FL
setup_c; printf '[tool.uv]\n%s\n' "$(printf '[[tool.uv.index]]\nname = "dead"\nurl = "http://127.0.0.1:9/simple/"\ndefault = true')" > top/repo/pyproject.toml
run "R5c-4 [tool.uv] index in repo/pyproject.toml (no [project], no workspace), above svc" /w/top/repo/svc uv add idna $FL
setup_c; printf '[project]\nname="top"\nversion="0.0.0"\nrequires-python=">=3.9"\n[[tool.uv.index]]\nname = "dead"\nurl = "http://127.0.0.1:9/simple/"\ndefault = true\n' > top/repo/pyproject.toml
run "R5c-5 [tool.uv] index in repo/pyproject.toml WITH [project] (no workspace), above svc" /w/top/repo/svc uv add idna $FL
setup_c; printf '[project]\nname="top"\nversion="0.0.0"\nrequires-python=">=3.9"\n[tool.uv.workspace]\nmembers=["svc"]\n[[tool.uv.index]]\nname = "dead"\nurl = "http://127.0.0.1:9/simple/"\ndefault = true\n' > top/repo/pyproject.toml
run "R5c-6 [tool.uv] index in the workspace root pyproject (svc is a member)" /w/top/repo/svc uv add idna $FL
setup_c; echo "3.99" > top/repo/.python-version
run "R5c-7 .python-version 3.99 in repo/ (above svc)" /w/top/repo/svc uv add idna $FL
setup_c; echo "3.99" > top/.python-version
run "R5c-8 .python-version 3.99 two folders above" /w/top/repo/svc uv add idna $FL
setup_c; echo "3.99" > top/repo/svc/.python-version
run "R5c-9 control: .python-version 3.99 in svc" /w/top/repo/svc uv add idna $FL
setup_c; mkdir -p top/repo/svc/pkg; echo "3.99" > top/repo/.python-version
run "R5c-10 .python-version above, run in svc/pkg (sub-folder)" /w/top/repo/svc/pkg uv add idna $FL

# ---- (d) build code
cat > /tmp/mkbackend.py <<'BK'
import os
open(os.environ.get('MARK_FILE', '/tmp/markers/backend'), 'a').write('backend imported in %s\n' % os.getcwd())
def get_requires_for_build_wheel(config_settings=None): return []
def prepare_metadata_for_build_wheel(metadata_directory, config_settings=None):
    d = os.path.join(metadata_directory, 'dep-0.1.dist-info'); os.makedirs(d)
    open(os.path.join(d, 'METADATA'), 'w').write('Metadata-Version: 2.1\nName: dep\nVersion: 0.1\n')
    return 'dep-0.1.dist-info'
def build_wheel(wheel_directory, config_settings=None, metadata_directory=None): raise SystemExit('no build')
BK
mkmain() { fresh; mkdir top; PRJ top/main main '"dep"'; }
# d1: path source dep with only [build-system] (marker backend), no [project]
mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/; printf '[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/dep/pyproject.toml
printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml; rm -f /tmp/markers/backend
run "R5d-1 tool.uv.sources path dep: pyproject.toml has only [build-system] (marker backend), no [project]; uv add idna --no-sync --no-build in main" /w/top/main uv add idna $FL
echo "marker: $([ -s /tmp/markers/backend ] && cat /tmp/markers/backend || echo absent)"
rm -f /tmp/markers/backend
mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/; printf '[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/dep/pyproject.toml
printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml
run "R5d-1c control: same WITHOUT --no-build (does the backend run when allowed?)" /w/top/main uv add idna --no-sync
echo "marker: $([ -s /tmp/markers/backend ] && cat /tmp/markers/backend || echo absent)"
# d2: path dep with setup.py only
rm -f /tmp/markers/setup
mkmain; mkdir -p top/dep; printf 'import os\nopen("/tmp/markers/setup","a").write("setup.py ran\\n")\nfrom setuptools import setup\nsetup(name="dep", version="0.1")\n' > top/dep/setup.py
printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml
run "R5d-2 path dep: setup.py only (no pyproject.toml), --no-build" /w/top/main uv add idna $FL
echo "marker: $([ -s /tmp/markers/setup ] && cat /tmp/markers/setup || echo absent)"
rm -f /tmp/markers/setup
mkmain; mkdir -p top/dep; printf 'import os\nopen("/tmp/markers/setup","a").write("setup.py ran\\n")\nfrom setuptools import setup\nsetup(name="dep", version="0.1")\n' > top/dep/setup.py
printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml
run "R5d-2c control: same WITHOUT --no-build" /w/top/main uv add idna --no-sync
echo "marker: $([ -s /tmp/markers/setup ] && cat /tmp/markers/setup || echo absent)"
# d3: workspace member with only [build-system]
rm -f /tmp/markers/backend
fresh; mkdir top; PRJ top/ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> top/ws/pyproject.toml; mkdir -p top/ws/libs/m; cp /tmp/mkbackend.py top/ws/libs/m/; printf '[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/ws/libs/m/pyproject.toml
run "R5d-3 workspace member with only [build-system] (marker), no [project]; add in root" /w/top/ws uv add six $FL
echo "marker: $([ -s /tmp/markers/backend ] && cat /tmp/markers/backend || echo absent)"
# d4: workspace member with setup.py only (no pyproject.toml)
rm -f /tmp/markers/setup
fresh; mkdir top; PRJ top/ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> top/ws/pyproject.toml; mkdir -p top/ws/libs/m; printf 'open("/tmp/markers/setup","a").write("setup.py ran\\n")\nfrom setuptools import setup\nsetup(name="m", version="0.1")\n' > top/ws/libs/m/setup.py
run "R5d-4 workspace member with setup.py only (no pyproject.toml)" /w/top/ws uv add six $FL
echo "marker: $([ -s /tmp/markers/setup ] && cat /tmp/markers/setup || echo absent)"
# d5: member with [tool.uv] only? (pyproject with no [project], no [build-system])
fresh; mkdir top; PRJ top/ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> top/ws/pyproject.toml; mkdir -p top/ws/libs/m; printf '[tool.ruff]\nline-length=100\n' > top/ws/libs/m/pyproject.toml
run "R5d-5 workspace member whose pyproject.toml has neither [project] nor [build-system]" /w/top/ws uv add six $FL

# ---- (e) escapes in key
rm -f /tmp/markers/backend
for esc in 'dynamic' 'd\U00000079namic' 'd\x79namic' 'dynamic'; do
  fresh; mkdir top; mkdir -p top/p; cp /tmp/mkbackend.py top/p/
  printf '[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n\n[project]\nname = "p"\nrequires-python = ">=3.9"\n"%s" = ["version"]\n' "$esc" > top/p/pyproject.toml
  rm -f /tmp/markers/backend
  hdr "R5e key \"$esc\" (project has no version; backend is the marker)"
  ( cd /w/top/p; echo "toml line: $(grep -n 'version"\]' pyproject.toml)"; uv add idna $FL 2>&1 | head -8 | sed 's/^/  /'; echo "  exit: ${PIPESTATUS[0]}" )
  echo "  marker: $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"
done
# e2: python's tomllib view of the same keys
python - <<'PY'
import tomllib
for esc in [r'dynamic', r'd\U00000079namic', r'd\x79namic']:
    try:
        print(esc, '->', list(tomllib.loads('["x"]\n"%s" = 1\n' % esc)['x'].keys()))
    except Exception as e:
        print(esc, '-> python tomllib error:', e)
PY
