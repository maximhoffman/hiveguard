. /work/scripts/lib.sh
export HOME=/root
pip install -q uv >/dev/null 2>&1
echo "$(uv --version) ; $(python --version)"
export UV_CACHE_DIR=/ucache UV_PYTHON_DOWNLOADS=never UV_NO_PROGRESS=1 UV_HTTP_RETRIES=0
mkdir -p /tmp/markers
FL="--no-sync --no-build"
cat > /tmp/mkbackend.py <<'BK'
import os
open('/tmp/markers/backend', 'a').write('backend imported in %s\n' % os.getcwd())
def get_requires_for_build_wheel(config_settings=None): return []
def prepare_metadata_for_build_wheel(metadata_directory, config_settings=None):
    d = os.path.join(metadata_directory, 'dep-0.1.dist-info'); os.makedirs(d)
    open(os.path.join(d, 'METADATA'), 'w').write('Metadata-Version: 2.1\nName: dep\nVersion: 0.1\n')
    return 'dep-0.1.dist-info'
def build_wheel(wheel_directory, config_settings=None, metadata_directory=None): raise SystemExit('no build')
BK
PRJ() { mkdir -p "$1"; printf '[project]\nname = "%s"\nversion = "0.1.0"\nrequires-python = ">=3.9"\ndependencies = [%s]\n' "$2" "$3" > "$1/pyproject.toml"; }
mkmain() { fresh; mkdir top; PRJ top/main main '"dep"'; printf '\n[tool.uv.sources]\ndep = { path = "../dep" }\n' >> top/main/pyproject.toml; }
full() { ( cd "$1"; shift; echo "  cmd: $*"; "$@" 2>&1 | sed 's/^/  | /'; echo "  exit: ${PIPESTATUS[0]}" ); }

hdr "R5d-1 full messages: path dep with only [build-system] (marker backend)"
mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/; printf '[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/dep/pyproject.toml; rm -f /tmp/markers/backend
full /w/top/main uv add idna $FL; echo "  marker: $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"; lk /w/top
hdr "R5d-2 full messages: path dep with setup.py only"
mkmain; mkdir -p top/dep; printf 'open("/tmp/markers/setup","a").write("setup.py ran\\n")\nfrom setuptools import setup\nsetup(name="dep", version="0.1")\n' > top/dep/setup.py; rm -f /tmp/markers/setup
full /w/top/main uv add idna $FL; echo "  marker: $([ -s /tmp/markers/setup ] && echo PRESENT || echo absent)"; lk /w/top
hdr "R5d-6 path dep with [project] static + [build-system] (marker backend): is the backend started under --no-build?"
mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/; printf '[project]\nname="dep"\nversion="0.1"\nrequires-python=">=3.9"\n[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/dep/pyproject.toml; rm -f /tmp/markers/backend
full /w/top/main uv add idna $FL; echo "  marker: $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"; lk /w/top
hdr "R5d-7 path dep with [project] with dynamic version: --no-build"
mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/; printf '[project]\nname="dep"\ndynamic=["version"]\nrequires-python=">=3.9"\n[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' > top/dep/pyproject.toml; rm -f /tmp/markers/backend
full /w/top/main uv add idna $FL; echo "  marker: $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"

# (e) discriminating test: path dep is fully static EXCEPT a key that is 'dynamic' only if the escape is accepted
for esc in 'dynamic' 'dynamic' 'd\U00000079namic' 'd\x79namic' 'dynamic'; do
  hdr "R5e key \"$esc\" = [\"dependencies\"] in dep/[project]; main has path source; --no-build"
  mkmain; mkdir -p top/dep; cp /tmp/mkbackend.py top/dep/
  printf '[project]\nname="dep"\nversion="0.1"\nrequires-python=">=3.9"\n"%s" = ["dependencies"]\n[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' "$esc" > top/dep/pyproject.toml; rm -f /tmp/markers/backend
  echo "  toml line: $(grep -n 'dependencies"\]' top/dep/pyproject.toml)"
  full /w/top/main uv add idna $FL | head -9; echo "  marker (with --no-build): $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"
done
hdr "R5e same keys, member is the ROOT project itself (workspace member case) : uv lock --no-build"
for esc in 'dynamic' 'dynamic' 'd\x79namic'; do
  fresh; mkdir top; mkdir -p top/p; cp /tmp/mkbackend.py top/p/
  printf '[project]\nname="p"\nversion="0.1"\nrequires-python=">=3.9"\n"%s" = ["dependencies"]\n[build-system]\nrequires = []\nbuild-backend = "mkbackend"\nbackend-path = ["."]\n' "$esc" > top/p/pyproject.toml; rm -f /tmp/markers/backend
  echo "key \"$esc\":"; full /w/top/p uv add idna $FL | head -8; echo "  marker: $([ -s /tmp/markers/backend ] && echo PRESENT || echo absent)"
done

# ---- R6 uv
hdr "R6 uv: member folder is a symlink to a folder outside the workspace; a member whose pyproject.toml is a symlink"
fresh; mkdir -p outside/m ws/libs/c ws/libs/n
PRJ ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> ws/pyproject.toml
PRJ ws/libs/c c ''
PRJ outside/m m ''; ln -s ../../outside/m ws/libs/m
PRJ outside nfile '' ; mv outside/pyproject.toml outside/n.toml; ln -s ../../../outside/n.toml ws/libs/n/pyproject.toml
ls -l ws/libs ws/libs/n | sed 's/^/  /'
( cd ws; uv add six $FL 2>&1 | sed 's/^/  | /'; echo "  exit: ${PIPESTATUS[0]}"; lk .; echo "members named in uv.lock:"; grep -n '^name = "\(c\|m\|nfile\|n\)"' uv.lock | sed 's/^/    /' )
# retry with only the dir symlink / only the manifest symlink to see which one is the problem
fresh; mkdir -p outside/m ws/libs/c
PRJ ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> ws/pyproject.toml; PRJ ws/libs/c c ''; PRJ outside/m m ''; ln -s ../../outside/m ws/libs/m
echo "--- only dir symlink:"; ( cd ws; uv add six $FL 2>&1 | sed 's/^/  | /'; echo "  exit: ${PIPESTATUS[0]}"; grep -n '^name = "\(c\|m\)"' uv.lock | sed 's/^/    /' )
fresh; mkdir -p outside ws/libs/c ws/libs/n
PRJ ws ws '"idna"'; printf '\n[tool.uv.workspace]\nmembers = ["libs/*"]\n' >> ws/pyproject.toml; PRJ ws/libs/c c ''
PRJ outside nfile '' ; mv outside/pyproject.toml outside/n.toml; ln -s ../../../outside/n.toml ws/libs/n/pyproject.toml
echo "--- only manifest symlink:"; ( cd ws; uv add six $FL 2>&1 | sed 's/^/  | /'; echo "  exit: ${PIPESTATUS[0]}"; grep -n '^name = "\(c\|nfile\|n\)"' uv.lock | sed 's/^/    /' )

# ---- R7 uv
hdr "R7 uv"
base() { fresh; mkdir p; PRJ p p '"idna>=3.0"'; ( cd p; uv lock >/dev/null 2>&1 ); }
c7() { lbl=$1; shift; base; b=$(sha256sum p/uv.lock | cut -c1-12); pb=$(sha256sum p/pyproject.toml | cut -c1-12); cp p/uv.lock /tmp/lock.before; cp p/pyproject.toml /tmp/pp.before
  ( cd p; uv "$@" > /tmp/o.txt 2>&1; echo $? > /tmp/ec ); a=$(sha256sum p/uv.lock | cut -c1-12); pa=$(sha256sum p/pyproject.toml | cut -c1-12)
  printf '%-40s exit=%s lock %s -> %s (%s)  manifest %s\n' "$lbl" "$(cat /tmp/ec)" "$b" "$a" "$([ $b = $a ] && echo UNCHANGED || echo CHANGED)" "$([ $pb = $pa ] && echo unchanged || echo changed)"
  diff /tmp/pp.before p/pyproject.toml | sed 's/^/        manifest diff: /' | head -6; [ $b != $a ] && diff /tmp/lock.before p/uv.lock | head -6 | sed 's/^/        lock diff: /'; }
c7 "uv add idna" add idna $FL
c7 'uv add "idna>=3.0" (same spec)' add "idna>=3.0" $FL
c7 'uv add --dev "idna>=3.0"' add --dev "idna>=3.0" $FL
c7 "uv add --dev idna" add --dev idna $FL
c7 "control: uv add six" add six $FL
