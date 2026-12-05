#!/usr/bin/env bash
# add-go.test.sh — bin/add-resolve-go.sh: `hiveguard add go` (plan T7, design
# D§5.6; the mode B transfer is critical core C).
#
# The real safe-add, gate and project helper run in the sandbox; `go` and
# osv-scanner are stubs. The go stub branches on its verb (version, env,
# mod init, mod edit, get, list, install), is steered by files in $STUBS, and
# records argv, cwd, environment and folder listing per call. The shell
# guard is the shipped file, untouched: after hiveguard's own check it steps
# aside with one line and passes the install through to the stub.
#
# Fully offline; nothing outside the sandbox is written.
#
# Usage: bash tests/add-go.test.sh
set -uo pipefail          # deliberately not -e: a failed check must not abort

# shellcheck source=add-helpers.sh
. "$(cd "$(dirname "$0")" && pwd)/add-helpers.sh"
command -v jq >/dev/null || { echo "FAIL jq not installed"; exit 1; }
add_sandbox

RES="$SB/bin/add-resolve-go.sh"
WORK="$(cd "$SB/work" && pwd -P)"
# The mode B template of D§5.6, byte for byte.
TPL='{{.ImportPath}} {{with .Module}}{{.Path}} {{.Version}} main={{.Main}}{{with .Replace}} replace={{.Path}} {{.Version}}{{end}}{{end}}'
XTEXT='golang.org/x/text v0.0.0-20170915032832-14c0d48ead0c'

# The two listings of fixture go-list-modb.txt: the plain one, and the one of
# the project with a version replace and a local replace.
awk '/^# ---/ { exit } /^#/ { next } { print }' "$HG_FIX/go-list-modb.txt" > "$SB/list-quote.txt"
awk 'f && !/^#/ { print } /^# ---/ { f = 1 }' "$HG_FIX/go-list-modb.txt" > "$SB/list-replace-local.txt"
grep -v localdep "$SB/list-replace-local.txt" > "$SB/list-replace.txt"

# A project (mode B) and files a `*` would match (hostile arguments).
mkdir -p "$WORK/proj"
printf 'module example.invalid/proj\n\ngo 1.21\n\nrequire rsc.io/quote v1.5.2\n' > "$WORK/proj/go.mod"
printf 'rsc.io/quote v1.5.2 h1:abc=\nrsc.io/quote v1.5.2/go.mod h1:def=\n' > "$WORK/proj/go.sum"
printf 'x\n' > "$WORK/a bx"; printf 'y\n' > "$WORK/a by"
snapshot_tree "$WORK" "$SB/work.before"
cd "$WORK" || exit 1

# --- the go stub ---------------------------------------------------------------
# Files in $STUBS that steer it:
#   go.gomod go.gowork go.goflags   the three lines of `go env GOMOD GOWORK GOFLAGS`
#   go.modjson                      what `go mod edit -json` prints
#   go.getmod                       the go.mod `go get` leaves in its folder
#   go.list.out                     what `go list` prints
#   go.version.out                  what `go version` prints (default go1.27.3)
#   go.fail.<verb> / go.err.<verb>  exit code / stderr of that verb
#   go.sleep.<verb>                 sleep 20 s first (pid in go.pid)
#   go.noise.<verb>                 get: binary go.mod; list: binary output
#   go.silent                       every verb but install: exit 0, no output
#   go.touchreal                    list: append to the file named in it
#   go.touchcopy                    list: append to ./go.sum
#   go.envout                       env: print this file instead of the three lines
#   go.depmod                       get: the go.mod each required module has in the
#                                   download cache (default: module line, go 1.21)
#   go.nodl                         get: write nothing into the download cache
# Recorded per call n: go.argv.n, go.env.n, go.cwd.n, go.ls.n (folder listing);
# the install records go.tmpgone: whether the run's temp folder still exists.
mk_go() {
  stub_reset go
  rm -f "$STUBS"/go.fail.* "$STUBS"/go.err.* "$STUBS"/go.sleep.* "$STUBS"/go.noise.* \
        "$STUBS"/go.env.* "$STUBS"/go.cwd.* "$STUBS"/go.ls.* "$STUBS/go.silent" \
        "$STUBS/go.tmp" "$STUBS/go.tmpgone" "$STUBS/go.pid" "$STUBS/go.version.out" \
        "$STUBS/go.touchreal" "$STUBS/go.touchcopy" "$STUBS/go.envout" "$STUBS/go.depmod" \
        "$STUBS/go.nodl"
  : > "$STUBS/go.gomod"; : > "$STUBS/go.gowork"; : > "$STUBS/go.goflags"
  printf '{"Module":{"Path":"example.invalid/proj"},"Go":"1.21"}\n' > "$STUBS/go.modjson"
  cp "$HG_FIX/go-quote.mod.txt" "$STUBS/go.getmod"
  cp "$SB/list-quote.txt" "$STUBS/go.list.out"
  stub_script go <<'EOF'
cp "$_d/go.env" "$_d/go.env.$HG_STUB_CALL"
pwd > "$_d/go.cwd.$HG_STUB_CALL"
ls -A > "$_d/go.ls.$HG_STUB_CALL"
v="$1"; [ "$1" = mod ] && v="mod-$2"
if [ "$v" = install ]; then
  t="$(cat "$_d/go.tmp" 2>/dev/null)"
  if [ -n "$t" ] && [ -d "$t" ]; then echo present > "$_d/go.tmpgone"; else echo gone > "$_d/go.tmpgone"; fi
  exit 0
fi
p="$(pwd)"
case "$p" in
  */go) echo "${p%/go}" > "$_d/go.tmp" ;;
  */go/*) echo "${p%/go/*}" > "$_d/go.tmp" ;;
esac
[ -f "$_d/go.silent" ] && exit 0
if [ -f "$_d/go.sleep.$v" ]; then echo $$ > "$_d/go.pid"; sleep 20; fi
if [ -f "$_d/go.fail.$v" ]; then
  [ -f "$_d/go.err.$v" ] && cat "$_d/go.err.$v" >&2
  exit "$(cat "$_d/go.fail.$v")"
fi
case "$v" in
  version)
    if [ -f "$_d/go.version.out" ]; then cat "$_d/go.version.out"; else echo "go version go1.27.3 darwin/arm64"; fi ;;
  env)
    if [ -f "$_d/go.envout" ]; then cat "$_d/go.envout"
    else printf '%s\n%s\n%s\n' "$(cat "$_d/go.gomod")" "$(cat "$_d/go.gowork")" "$(cat "$_d/go.goflags")"; fi ;;
  mod-init)
    printf 'module %s\n\ngo 1.27.3\n' "$3" > go.mod ;;
  mod-edit)
    cat "$_d/go.modjson" ;;
  get)
    echo "go: downloading rsc.io/quote v1.5.2" >&2
    if [ -f "$_d/go.noise.get" ]; then printf '\001\002\377\376 binary\000noise' > go.mod
    else cp "$_d/go.getmod" go.mod; fi
    # What the real go get leaves in the download cache: one .mod per module
    # (only ever under the GOMODCACHE the check set, inside the temp folder).
    if [ ! -f "$_d/go.nodl" ] && [ -n "${GOMODCACHE:-}" ]; then
      awk '/^require \(/ { f = 1; next } f && /^\)/ { f = 0 } f { print $1, $2 } /^require [^(]/ { print $2, $3 }' go.mod 2>/dev/null |
      while read -r m v; do
        em="$(printf '%s' "$m" | sed 's/[A-Z]/!&/g' | tr 'A-Z' 'a-z')"
        ev="$(printf '%s' "$v" | sed 's/[A-Z]/!&/g' | tr 'A-Z' 'a-z')"
        mkdir -p "$GOMODCACHE/cache/download/$em/@v"
        if [ -f "$_d/go.depmod" ]; then cp "$_d/go.depmod" "$GOMODCACHE/cache/download/$em/@v/$ev.mod"
        else printf 'module %s\n\ngo 1.21\n' "$m" > "$GOMODCACHE/cache/download/$em/@v/$ev.mod"; fi
      done
    fi ;;
  list)
    [ -f "$_d/go.touchreal" ] && echo '// changed' >> "$(cat "$_d/go.touchreal")"
    [ -f "$_d/go.touchcopy" ] && echo 'x v1 h1:x=' >> go.sum
    if [ -f "$_d/go.noise.list" ]; then printf '\001\002\377\376 binary\000noise\n'
    else cat "$_d/go.list.out"; fi ;;
esac
exit 0
EOF
}

# The verb of call n ("mod-init", "get", …).
go_verb() {
  local a b
  a="$(sed -n 1p "$STUBS/go.argv.$1")"; b="$(sed -n 2p "$STUBS/go.argv.$1")"
  if [ "$a" = mod ]; then printf 'mod-%s\n' "$b"; else printf '%s\n' "$a"; fi
}
# The numbers of the calls with that verb, one per line.
go_calls() {
  local n k=1
  n="$(stub_calls go)"
  while [ "$k" -le "$n" ]; do
    [ "$(go_verb "$k")" = "$1" ] && printf '%s\n' "$k"
    k=$((k + 1))
  done
  return 0
}
go_call() { go_calls "$1" | tail -n 1; }   # the last call with that verb
go_verbs() {                                # every verb, in order, space-separated
  local n k=1 s=""
  n="$(stub_calls go)"
  while [ "$k" -le "$n" ]; do s="$s $(go_verb "$k")"; k=$((k + 1)); done
  printf '%s\n' "${s# }"
}
argv_of() { cat "$STUBS/go.argv.$1"; }
# The run's temp folder, as the go stub saw it.
run_tmp() { cat "$STUBS/go.tmp" 2>/dev/null; }

# The scanner stub, plus a copy of every -L file: $STUBS/osv.lock.<k> and its
# name in osv.lockname.<k> (the run's temp folder is gone afterwards).
osv_keep() {  # exit spec-file
  rm -f "$STUBS"/osv.lock.* "$STUBS"/osv.lockname.*
  stub_reset osv-scanner
  stub_osv "$1" "$2"
  { head -n 2 "$STUBS/osv-scanner"
    cat <<'EOF'
_k=0; _p=""
for _a in "$@"; do
  if [ "$_p" = "-L" ]; then
    _k=$((_k + 1)); cp "$_a" "$_d/osv.lock.$_k"; basename "$_a" > "$_d/osv.lockname.$_k"
  fi
  _p="$_a"
done
EOF
    tail -n +3 "$STUBS/osv-scanner"; } > "$SB/osv.new"
  mv "$SB/osv.new" "$STUBS/osv-scanner"; chmod +x "$STUBS/osv-scanner"
}

has() { case "$ADD_OUT" in *"$1"*) return 0 ;; esac; return 1; }
line_in() { printf '%s\n' "$2" | grep -q -x -F -e "$1"; }   # exact line in text
spec() { printf '%s\n' "$@" > "$SB/spec.txt"; printf '%s\n' "$SB/spec.txt"; }

SPEC_A3="$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2' '1 rsc.io/sampler v1.3.0')"
cp "$SPEC_A3" "$SB/spec-a3.txt"; SPEC_A3="$SB/spec-a3.txt"

# The four variables of D§5.6 in one recorded environment.
four_vars() {  # env-file tmp
  grep -q -x -F -e "GOMODCACHE=$2/go/modcache" "$1" \
    && grep -q -x -F -e 'GOFLAGS=-modcacherw' "$1" \
    && grep -q -x -F -e 'GOTOOLCHAIN=local' "$1" \
    && grep -q -x -F -e 'GOWORK=off' "$1"
}
# Every call except `env` and `install` carries the four variables.
check_four_everywhere() {  # label
  local n k=1 bad="" v t
  t="$(run_tmp)"; n="$(stub_calls go)"
  while [ "$k" -le "$n" ]; do
    v="$(go_verb "$k")"
    case "$v" in env|install) ;; *) four_vars "$STUBS/go.env.$k" "$t" || bad="$bad $k:$v" ;; esac
    k=$((k + 1))
  done
  check "$1: GOMODCACHE, GOFLAGS, GOTOOLCHAIN, GOWORK on every check call" "" "$bad"
}
# The install's environment carries nothing of the check (shared T2 case).
check_install_env() {  # label expected-cwd
  local k t
  k="$(go_call install)"; t="$(run_tmp)"
  check "$1: install ran" '[ -n "$k" ]'
  [ -n "$k" ] || return 0
  check "$1: install env has no GOMODCACHE" '! grep -q "^GOMODCACHE=" "$STUBS/go.env.$k"'
  check "$1: install env has no GOFLAGS" '! grep -q "^GOFLAGS=" "$STUBS/go.env.$k"'
  check "$1: install env has no GOTOOLCHAIN" '! grep -q "^GOTOOLCHAIN=" "$STUBS/go.env.$k"'
  check "$1: install env has no GOWORK" '! grep -q "^GOWORK=" "$STUBS/go.env.$k"'
  check "$1: install PATH has no temp folder" '[ -n "$t" ] && ! grep "^PATH=" "$STUBS/go.env.$k" | grep -q -F -e "$t"'
  check "$1: install argv has no temp path" '[ -n "$t" ] && ! grep -q -F -e "$t" "$STUBS/go.argv.$k"'
  check "$1: install cwd" "$2" "$(cat "$STUBS/go.cwd.$k")"
  check "$1: temp folder gone before the install" gone "$(cat "$STUBS/go.tmpgone" 2>/dev/null)"
}
# The expected synthetic go.mod of mode B.
synth() {  # pair…
  local p
  printf 'module hiveguard.invalid/resolve\n\ngo 1.27.3\n\nrequire (\n'
  for p in "$@"; do printf '\t%s\n' "$p"; done
  printf ')\n'
}
in_proj() { cd "$WORK/proj" && run_add "$@"; cd "$WORK" || exit 1; }

# =============================================================================
echo "--- 1. clean tree, mode A (a version named)"
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
T="$(run_tmp)"
check "A: exit 0" 0 "$ADD_RC"
check "A: first line" 'line_in "hiveguard add: checking rsc.io/quote@v1.5.2 (go) before installing" "$ADD_OUT"'
check "A: where line" 'line_in "resolved in an empty module at the version you named" "$ADD_OUT"'
check "A: count line" 'line_in "tree checked: 3 packages (go)" "$ADD_OUT"'
check "A: Go line names the toolchain" 'line_in "the Go toolchain itself (go1.27.3) is not covered by this check" "$ADD_OUT"'
check "A: clean" 'has "✓ checked and clean — no known vulnerabilities in the tree"'
check "A: installing line" 'line_in "→ installing: go install rsc.io/quote@v1.5.2" "$ADD_OUT"'
check "A: calls in order" "env version mod-init get list install" "$(go_verbs)"
check "A: go env runs in the temp folder, not yours" "$T/go" "$(cat "$STUBS/go.cwd.$(go_call env)")"
check "A: go env with GOTOOLCHAIN=local only" 'grep -q -x "GOTOOLCHAIN=local" "$STUBS/go.env.$(go_call env)" && ! grep -q "^GOFLAGS=" "$STUBS/go.env.$(go_call env)"'
check "A: mod init argv" "$(printf 'mod\ninit\nhiveguard.invalid/resolve')" "$(argv_of "$(go_call mod-init)")"
check "A: get argv" "$(printf 'get\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call get)")"
check "A: list argv (template, -mod=readonly, no version)" \
  "$(printf 'list\n-mod=readonly\n-deps\n-f\n%s\nrsc.io/quote' "$TPL")" "$(argv_of "$(go_call list)")"
check "A: get runs in its own folder" "$T/go/1" "$(cat "$STUBS/go.cwd.$(go_call get)")"
check "A: list runs in that folder" "$T/go/1" "$(cat "$STUBS/go.cwd.$(go_call list)")"
check "A: version runs in the temp folder" "$T/go" "$(cat "$STUBS/go.cwd.$(go_call version)")"
check_four_everywhere "A"
check_install_env "A" "$WORK"
check "A: install argv exact" "$(printf 'install\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call install)")"
check "A: scanner Go flag" 'grep -q -x -e "--no-call-analysis=go" "$STUBS/osv-scanner.argv"'
check "A: one lock, named go.mod" "go.mod" "$(cat "$STUBS"/osv.lockname.*)"
check "A: the lock is go get's go.mod" 'cmp -s "$STUBS/osv.lock.1" "$HG_FIX/go-quote.mod.txt"'
assert_tree_unchanged "$WORK" "$SB/work.before"

echo "--- 2. go missing (the resolver alone, on a PATH where no go is found)"
# safe-add puts /opt/homebrew/bin and /usr/local/bin on PATH itself, where a
# real go may lie: no case ever runs safe-add without the go stub. Here the
# gate and the resolver are loaded on their own, on a PATH without go.
NOGO_PATH=/usr/bin:/bin
if ( PATH="$NOGO_PATH"; command -v go >/dev/null 2>&1 ); then
  echo "skip go missing: a go is found on $NOGO_PATH — not run"
else
  mkdir -p "$SB/nogo"
  nogo="$( PATH="$NOGO_PATH"; . "$SB/bin/add-gate.sh"; . "$RES"
           USER_ARGS=(rsc.io/quote@v1.5.2); TMP="$SB/nogo"; HG_TIMEOUT=5; UNCHECKED_REASON=""
           hg_plan_go >/dev/null 2>&1; rc=0; hg_resolve_go >/dev/null 2>&1 || rc=$?
           printf '%s|%s' "$rc" "$UNCHECKED_REASON" )"
  check "missing: resolver returns 1 with the reason" "1|go is not installed" "$nogo"
  check "missing: nothing made in the temp folder" "" "$(ls -A "$SB/nogo")"
fi

echo "--- 3. go exits non-zero"
mk_go; osv_keep 0 "$SPEC_A3"
echo 1 > "$STUBS/go.fail.get"
printf 'go: downloading rsc.io/quote v9.9.9\ngo: rsc.io/quote@v9.9.9: invalid version: unknown revision v9.9.9\n' > "$STUBS/go.err.get"
run_add go rsc.io/quote@v9.9.9
check "fail: exit 3" 3 "$ADD_RC"
check "fail: reason carries go's line, not the download line" \
  'has "✖ NOT CHECKED — go could not resolve the tree (exit 1): go: rsc.io/quote@v9.9.9: invalid version: unknown revision v9.9.9"'
check "fail: install not run" "" "$(go_call install)"
check "fail: list not run" "" "$(go_call list)"
assert_not_run osv-scanner

# An import chain: the first line carries no cause, the last one does (final fix wave B9).
mk_go; osv_keep 0 "$SPEC_A3"
echo 1 > "$STUBS/go.fail.get"
printf 'go: downloading github.com/coredns/coredns v1.6.0\ngo: github.com/coredns/coredns@v1.6.0 imports\n\tgithub.com/coredns/coredns/plugin/x imports\n\tgithub.com/miekg/dns: cannot find module providing package github.com/miekg/dns\n\n' > "$STUBS/go.err.get"
run_add go github.com/coredns/coredns@v1.6.0
check "import chain: exit 3" 3 "$ADD_RC"
check "import chain: reason names the first and the last line, on one line" \
  'line_in "✖ NOT CHECKED — go could not resolve the tree (exit 1): go: github.com/coredns/coredns@v1.6.0 imports … github.com/miekg/dns: cannot find module providing package github.com/miekg/dns" "$ADD_OUT"'
check "import chain: install not run" "" "$(go_call install)"

echo "--- 3b. go version and go mod init fail"
mk_go; osv_keep 0 "$SPEC_A3"; echo 2 > "$STUBS/go.fail.version"; echo "go: broken toolchain" > "$STUBS/go.err.version"
run_add go rsc.io/quote@v1.5.2
check "version fails: exit 3" 3 "$ADD_RC"
check "version fails: reason" 'has "go could not resolve the tree (exit 2): go: broken toolchain"'
mk_go; osv_keep 0 "$SPEC_A3"; echo 1 > "$STUBS/go.fail.mod-init"; echo "go: cannot write go.mod" > "$STUBS/go.err.mod-init"
run_add go rsc.io/quote@v1.5.2
check "init fails: exit 3" 3 "$ADD_RC"
check "init fails: reason" 'has "go could not resolve the tree (exit 1): go: cannot write go.mod"'
check "init fails: get not run" "" "$(go_call get)"

echo "--- 4. unknown flag and flag forms"
for args in "-foo rsc.io/quote@v1.5.2" "-mod=mod rsc.io/quote@v1.5.2" "-modfile=x.mod rsc.io/quote@v1.5.2" \
            "rsc.io/quote@v1.5.2 -v" "-ldflags" "--v rsc.io/quote@v1.5.2"; do
  mk_go; osv_keep 0 "$SPEC_A3"
  # shellcheck disable=SC2086
  run_add go $args
  w="${args%% *}"; [ "$args" = "rsc.io/quote@v1.5.2 -v" ] && w="-v"
  check "flag '$args': exit 3" 3 "$ADD_RC"
  check "flag '$args': not understood" 'has "✖ NOT CHECKED — '"'$w'"' is not understood by the check (go)"'
  assert_not_run go
done
mk_go; osv_keep 0 "$SPEC_A3"
run_add go -v -x -trimpath -ldflags "-s -w" -gcflags=all=-N rsc.io/quote@v1.5.2
check "known flags: exit 0" 0 "$ADD_RC"
check "known flags: install argv keeps them" \
  "$(printf 'install\n-v\n-x\n-trimpath\n-ldflags\n-s -w\n-gcflags=all=-N\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call install)")"
check "known flags: not in the get argv" "$(printf 'get\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call get)")"

echo "--- 5. several packages"
mk_go
osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2' '1 rsc.io/sampler v1.3.0' \
                   "2 $XTEXT" '2 rsc.io/quote v1.5.2' '2 rsc.io/sampler v1.3.0')"
run_add go rsc.io/quote@v1.5.2 rsc.io/sampler@v1.3.0
T="$(run_tmp)"
check "several: exit 0" 0 "$ADD_RC"
check "several: label" 'line_in "hiveguard add: checking rsc.io/quote@v1.5.2, rsc.io/sampler@v1.3.0 (go) before installing" "$ADD_OUT"'
g1="$(go_calls get | sed -n 1p)"; g2="$(go_calls get | sed -n 2p)"
check "several: first get" "$(printf 'get\nrsc.io/quote@v1.5.2')" "$(argv_of "$g1")"
check "several: second get" "$(printf 'get\nrsc.io/sampler@v1.3.0')" "$(argv_of "$g2")"
check "several: folders of their own" "$T/go/1 $T/go/2" "$(cat "$STUBS/go.cwd.$g1") $(cat "$STUBS/go.cwd.$g2")"
check "several: second list names its target" "rsc.io/sampler" "$(tail -n 1 "$STUBS/go.argv.$(go_call list)")"
check "several: two locks, both go.mod" "go.mod go.mod" "$(cat "$STUBS/osv.lockname.1") $(cat "$STUBS/osv.lockname.2")"
check "several: install argv" "$(printf 'install\nrsc.io/quote@v1.5.2\nrsc.io/sampler@v1.3.0')" "$(argv_of "$(go_call install)")"
check_four_everywhere "several"

echo "--- 6. hostile arguments"
mk_go; osv_keep 0 "$SPEC_A3"
run_add go 'a b*'
check "blank-star: exit 3" 3 "$ADD_RC"
check "blank-star: named as typed" 'has "✖ NOT CHECKED — '"'a b*'"' is not understood by the check (go)"'
assert_not_run go
mk_go; run_add go ''
check "empty: exit 3" 3 "$ADD_RC"
check "empty: refused" 'has "✖ NOT CHECKED — '"''"' is not understood by the check (go)"'
assert_not_run go
mk_go; run_add go -- rsc.io/quote@v1.5.2
check "dashdash: exit 3" 3 "$ADD_RC"
check "dashdash: refused" 'has "✖ NOT CHECKED — '"'--'"' is not understood by the check (go)"'
assert_not_run go
mk_go; run_add go "$(printf 'rsc.io/quote\n@v1')"
check "newline: exit 3" 3 "$ADD_RC"
check "newline: refused without printing it" 'has "✖ NOT CHECKED — an argument with a control character is not understood by the check (go)"'
assert_not_run go
mk_go; run_add --allow-unchecked go 'a b*'
check "blank-star allow-unchecked: exit 0" 0 "$ADD_RC"
check "blank-star allow-unchecked: one argv word" "$(printf 'install\na b*')" "$(argv_of "$(go_call install)")"
check "blank-star allow-unchecked: only the install ran" "install" "$(go_verbs)"
for t in /abs/path@v1.0.0 ./cmd/x@v1.0.0 'example.com/a/...@v1.0.0' cmd/gofmt 'rsc.io/quote@v1@v2' \
         'rsc.io/quote@' 'rsc.io/quote@none' 'rsc.io//quote@v1.0.0' 'https://rsc.io/quote'; do
  mk_go; run_add go "$t"
  check "target '$t': exit 3" 3 "$ADD_RC"
  check "target '$t': refused naming it" 'has "✖ NOT CHECKED — '"'$t'"' is not"'
  assert_not_run go
done
assert_tree_unchanged "$WORK" "$SB/work.before"

echo "--- 7. status checks"
mk_go; osv_keep 0 "$SPEC_A3"; : > "$STUBS/go.silent"
run_add go rsc.io/quote@v1.5.2
check "silent: exit 3" 3 "$ADD_RC"
check "silent: never clean" '! has "checked and clean"'
check "silent: install not run" "" "$(go_call install)"
mk_go; osv_keep 0 "$SPEC_A3"; : > "$STUBS/go.noise.get"
run_add go rsc.io/quote@v1.5.2
check "noise go.mod: exit 3" 3 "$ADD_RC"
check "noise go.mod: never clean" '! has "checked and clean"'
mk_go; osv_keep 0 "$SPEC_A3"; : > "$STUBS/go.noise.list"
run_add go rsc.io/quote@v1.5.2
check "noise list: exit 3" 3 "$ADD_RC"
check "noise list: reason" 'has "✖ NOT CHECKED — the output of go list could not be read"'
assert_not_run osv-scanner
mk_go; osv_keep 0 "$SPEC_A3"; : > "$STUBS/go.list.out"
run_add go rsc.io/quote@v1.5.2
check "empty list: exit 3" 3 "$ADD_RC"
assert_not_run osv-scanner

echo "--- 8. return codes"
mk_go; osv_keep 0 "$SPEC_A3"; echo 3 > "$STUBS/go.fail.get"; echo "go: boom" > "$STUBS/go.err.get"
run_add go rsc.io/quote@v1.5.2
check "exit 3 from go: exit 3" 3 "$ADD_RC"
check "exit 3 from go: could-not-resolve reason" 'has "✖ NOT CHECKED — go could not resolve the tree (exit 3): go: boom"'

echo "--- 9. time limit"
mk_go; osv_keep 0 "$SPEC_A3"
# macOS checks a newly written executable on its first run, which can take
# seconds under load; the stub is run once here so that only the get is slow.
( cd "$SB" && PATH="$HG_TEST_PATH" "$STUBS/go" version >/dev/null 2>&1 )
rm -f "$STUBS/go.calls" "$STUBS/go.argv" "$STUBS"/go.argv.* "$STUBS"/go.env.* "$STUBS"/go.cwd.* "$STUBS"/go.ls.*
: > "$STUBS/go.sleep.get"
export HIVEGUARD_ADD_TIMEOUT=4
run_add go rsc.io/quote@v1.5.2
unset HIVEGUARD_ADD_TIMEOUT
check "limit: exit 3" 3 "$ADD_RC"
check "limit: reason" 'has "✖ NOT CHECKED — resolving took longer than 4s"'
check "limit: the get was the call cut" get "$(go_verb "$(stub_calls go)")"
check "limit: the stub is gone" '[ -s "$STUBS/go.pid" ] && ! kill -0 "$(cat "$STUBS/go.pid")" 2>/dev/null'

echo "--- 10. names and state (static, on the resolver's text)"
code="$(grep -v -E '^[[:space:]]*#' "$RES")"
fns="$(printf '%s\n' "$code" | sed -n -E 's/^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*\(\)[[:space:]]*\{.*/\1/p')"
bad_fn="$(printf '%s\n' "$fns" | grep -v -E '^(hg_plan_go|hg_resolve_go|_hgr_go_[A-Za-z0-9_]+)$' || true)"
check "static: functions defined" '[ -n "$fns" ]'
check "static: only hg_plan_go, hg_resolve_go, _hgr_go_*" "" "$bad_fn"
bad_cmd="$(printf '%s\n' "$code" | grep -n -E '(^|[;&|({]|then|do|else)[[:space:]]*(export|declare[[:space:]]+-x|exit|hg_exit|trap|umask|shopt|eval|set[[:space:]]+[-+])([[:space:]]|$)' || true)"
check "static: no export, exit, trap, umask, shopt, eval, set" "" "$bad_cmd"
bad_cd="$(printf '%s\n' "$code" | grep -n -E '(^|[;&|({]|then|do|else)[[:space:]]*cd[[:space:]]' | grep -v -E '_hgr_go_in\(\)' || true)"
check "static: cd only in _hgr_go_in" "" "$bad_cd"
bad_asg="$(printf '%s\n' "$code" | grep -n -E '(^|[[:space:];(])(PATH|IFS|TMP|MGR|USER_ARGS|_HG_[A-Za-z0-9_]*|_HGP_[A-Za-z0-9_]*|HG_[A-Za-z0-9_]*|GATE_[A-Za-z0-9_]*|PROJ_[A-Za-z0-9_]*)\+?=' \
  | grep -v -E 'IFS= read|local IFS' || true)"
check "static: no assignment to shared names" "" "$bad_asg"
check "static: bash -n" 'bash -n "$RES"'

echo "--- 11. mode selection: no version, in a project (mode B)"
mk_go; osv_keep 0 "$SPEC_A3"
printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
in_proj go rsc.io/quote
T="$(run_tmp)"
e="$(go_call env)"
check "B: exit 0" 0 "$ADD_RC"
check "B: calls in order" "env version mod-edit list install" "$(go_verbs)"
check "B: env is the first call" 1 "$e"
check "B: env argv" "$(printf 'env\nGOMOD\nGOWORK\nGOFLAGS')" "$(argv_of "$e")"
check "B: env runs in the user's folder" "$WORK/proj" "$(cat "$STUBS/go.cwd.$e")"
check "B: env call without GOWORK" '! grep -q "^GOWORK=" "$STUBS/go.env.$e"'
check "B: env call without GOFLAGS" '! grep -q "^GOFLAGS=" "$STUBS/go.env.$e"'
check "B: env call without GOMODCACHE" '! grep -q "^GOMODCACHE=" "$STUBS/go.env.$e"'
check "B: env call with GOTOOLCHAIN=local (no toolchain switch in your folder)" 'grep -q -x "GOTOOLCHAIN=local" "$STUBS/go.env.$e"'
check_four_everywhere "B"
check "B: where line" "resolved with this project's go.mod, in a throwaway copy — the tool is built with your project's versions" \
  "$(printf '%s\n' "$ADD_OUT" | grep '^resolved with')"
check "B: list argv byte for byte" "$(printf 'list\n-mod=readonly\n-deps\n-f\n%s\nrsc.io/quote' "$TPL")" "$(argv_of "$(go_call list)")"
check "B: mod edit argv" "$(printf 'mod\nedit\n-json')" "$(argv_of "$(go_call mod-edit)")"
check "B: mod edit runs on the copy" "$T/go/proj" "$(cat "$STUBS/go.cwd.$(go_call mod-edit)")"
check "B: list runs in the copy" "$T/go/proj" "$(cat "$STUBS/go.cwd.$(go_call list)")"
check "B: the copy holds go.mod and go.sum only" "$(printf 'go.mod\ngo.sum')" "$(LC_ALL=C sort "$STUBS/go.ls.$(go_call list)")"
check "B: synthetic go.mod, exactly the distinct modules" \
  "$(synth "$XTEXT" 'rsc.io/quote v1.5.2' 'rsc.io/sampler v1.3.0')" "$(cat "$STUBS/osv.lock.1")"
check "B: lock named go.mod" "go.mod" "$(cat "$STUBS"/osv.lockname.*)"
check "B: count line" 'line_in "tree checked: 3 packages (go)" "$ADD_OUT"'
check_install_env "B" "$WORK/proj"
check "B: install argv" "$(printf 'install\nrsc.io/quote')" "$(argv_of "$(go_call install)")"
assert_tree_unchanged "$WORK" "$SB/work.before"

for gw in "" off; do
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
  printf '%s\n' "$gw" > "$STUBS/go.gowork"
  in_proj go rsc.io/quote
  check "GOWORK '$gw': no workspace, exit 0" 0 "$ADD_RC"
done
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf '%s\n' "$WORK/go.work" > "$STUBS/go.gowork"
in_proj go rsc.io/quote
check "GOWORK path: exit 3" 3 "$ADD_RC"
check "GOWORK path: reason" 'has "✖ NOT CHECKED — Go workspaces (go.work) are not covered"'
check "GOWORK path: go list not started" "" "$(go_call list)"
check "GOWORK path: nothing installed" "" "$(go_call install)"
mk_go; osv_keep 0 "$SPEC_A3"; printf '/dev/null\n' > "$STUBS/go.gomod"; printf '%s\n' "$WORK/go.work" > "$STUBS/go.gowork"
run_add go rsc.io/quote
check "GOWORK path, no go.mod: exit 3" 3 "$ADD_RC"
check "GOWORK path, no go.mod: reason" 'has "Go workspaces (go.work) are not covered"'
mk_go; osv_keep 0 "$SPEC_A3"; echo 1 > "$STUBS/go.fail.env"; echo "go: bad env" > "$STUBS/go.err.env"
run_add go rsc.io/quote
check "env fails: exit 3" 3 "$ADD_RC"
check "env fails: reason" 'has "go could not resolve the tree (exit 1): go: bad env"'
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/nothere/go.mod" > "$STUBS/go.gomod"
in_proj go rsc.io/quote
check "GOMOD not a file: exit 3" 3 "$ADD_RC"
check "GOMOD not a file: list not started" "" "$(go_call list)"

echo "--- 12. mixed targets"
mk_go
run_add go rsc.io/quote@v1.5.2 rsc.io/sampler
check "mixed: exit 2" 2 "$ADD_RC"
check "mixed: usage message" 'printf "%s\n" "$ADD_ERR" | grep -q "every package or on none"'
assert_not_run go
mk_go; run_add go -v
check "flags only: exit 2" 2 "$ADD_RC"
check "flags only: no package" 'printf "%s\n" "$ADD_ERR" | grep -q -x "no package given"'

echo "--- 13. mode A: minimum count and the go.mod / go list match"
mk_go; osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2')"
run_add go rsc.io/quote@v1.5.2
check "min: scanner lists 2 of 3 → exit 3" 3 "$ADD_RC"
check "min: reason" 'has "✖ NOT CHECKED — the scanner read fewer packages than were resolved (2 of 3)"'
mk_go; osv_keep 0 "$SPEC_A3"
printf 'module hiveguard.invalid/resolve\n\ngo 1.27.3\n\nrequire (\n\trsc.io/quote v1.5.2 // indirect\n\trsc.io/sampler v1.3.0 // indirect\n)\n' > "$STUBS/go.getmod"
run_add go rsc.io/quote@v1.5.2
check "match: a built module missing from go.mod → exit 3" 3 "$ADD_RC"
check "match: reason" "has \"✖ NOT CHECKED — internal: go list built golang.org/x/text@v0.0.0-20170915032832-14c0d48ead0c, which the resolved go.mod does not list\""
assert_not_run osv-scanner
mk_go; osv_keep 0 "$SPEC_A3"
printf 'module hiveguard.invalid/resolve\n\ngo 1.27.3\n\nrequire (\n\trsc.io/quote v1.5.2\n\trsc.io/sampler v1.3.0\n\t%s\n)\n\nreplace rsc.io/quote => ../q\n' "$XTEXT" > "$STUBS/go.getmod"
run_add go rsc.io/quote@v1.5.2
check "go.mod with a replace line: exit 3" 3 "$ADD_RC"
check "go.mod with a replace line: reason" 'has "✖ NOT CHECKED — the go.mod written by go get could not be read"'
mk_go; osv_keep 0 "$SPEC_A3"
grep -v '^rsc.io/quote ' "$SB/list-quote.txt" > "$STUBS/go.list.out"
run_add go rsc.io/quote@v1.5.2
check "target not listed: exit 3" 3 "$ADD_RC"
check "target not listed: reason" 'has "✖ NOT CHECKED — internal: go list did not list rsc.io/quote"'
mk_go; osv_keep 0 "$SPEC_A3"; rm -f "$STUBS/go.getmod"; : > "$STUBS/go.getmod"
run_add go rsc.io/quote@v1.5.2
check "empty go.mod after get: exit 3" 3 "$ADD_RC"
mk_go; osv_keep 0 "$SPEC_A3"
awk '/^go / { print $0 " // => default GODEBUG has gotypesalias=0"; print "toolchain go1.27.3 // pinned"; next } { print }' \
  "$HG_FIX/go-quote.mod.txt" > "$STUBS/go.getmod"
run_add go rsc.io/quote@v1.5.2
check "go.mod after get, go and toolchain lines with comments: exit 0" 0 "$ADD_RC"
mk_go; osv_keep 0 "$SPEC_A3"
sed 's|^go \(.*\)$|go \1 extra // c|' "$HG_FIX/go-quote.mod.txt" > "$STUBS/go.getmod"
run_add go rsc.io/quote@v1.5.2
check "go.mod after get, go line with two values: exit 3" 3 "$ADD_RC"
check "go.mod after get, go line with two values: reason" 'has "✖ NOT CHECKED — the go.mod written by go get could not be read"'

echo "--- 14. mode B transfer"
mk_go; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"; cp "$SB/list-replace.txt" "$STUBS/go.list.out"
osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2' '1 rsc.io/sampler v1.3.1')"
in_proj go rsc.io/quote
check "replace: exit 0" 0 "$ADD_RC"
check "replace: the module under its replacement" \
  "$(synth "$XTEXT" 'rsc.io/quote v1.5.2' 'rsc.io/sampler v1.3.1')" "$(cat "$STUBS/osv.lock.1")"

mk_go; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"; cp "$SB/list-replace-local.txt" "$STUBS/go.list.out"
osv_keep 0 "$SPEC_A3"
in_proj go rsc.io/quote example.invalid/localdep
check "local replace: exit 3" 3 "$ADD_RC"
check "local replace: reason" 'has "✖ NOT CHECKED — the project replaces example.invalid/localdep with a local folder"'
assert_not_run osv-scanner

for t in example.invalid/proj example.invalid/proj/cmd/tool ./cmd/tool .; do
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
  in_proj go "$t"
  check "own module '$t': exit 3" 3 "$ADD_RC"
  check "own module '$t': reason" "has \"✖ NOT CHECKED — $t is part of this project, not a package to add — use: hiveguard scan\""
  check "own module '$t': go list not started" "" "$(go_call list)"
done
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
in_proj go example.invalid/project/cmd
check "prefix without a slash is not the own module: list ran" '[ -n "$(go_call list)" ]'

mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
{ cat "$SB/list-quote.txt"; echo 'example.invalid/proj/internal/x example.invalid/proj  main=true'; } > "$STUBS/go.list.out"
in_proj go rsc.io/quote
check "main=true: exit 3" 3 "$ADD_RC"
check "main=true: reason" 'has "✖ NOT CHECKED — example.invalid/proj/internal/x is part of this project, not a package to add — use: hiveguard scan"'
assert_not_run osv-scanner

mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf '{"Module":{"Path":""},"Go":"1.21"}\n' > "$STUBS/go.modjson"
in_proj go rsc.io/quote
check "empty module path: exit 3" 3 "$ADD_RC"
check "empty module path: reason" "has \"✖ NOT CHECKED — the module path in this project's go.mod could not be read\""
check "empty module path: go list not started" "" "$(go_call list)"

mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.touchreal"
cp "$WORK/proj/go.mod" "$SB/proj-go.mod.keep"
in_proj go rsc.io/quote
check "project changed: exit 3" 3 "$ADD_RC"
check "project changed: reason" "has \"✖ NOT CHECKED — internal: $WORK/proj/go.mod in your project changed during the check\""
cp "$SB/proj-go.mod.keep" "$WORK/proj/go.mod"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"; : > "$STUBS/go.touchcopy"
in_proj go rsc.io/quote
check "copy changed: exit 3" 3 "$ADD_RC"
check "copy changed: reason" 'has "✖ NOT CHECKED — internal: go changed go.sum in the throwaway copy during the check"'
assert_not_run osv-scanner

mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf -- '-tags=integration\n' > "$STUBS/go.goflags"
in_proj go rsc.io/quote
check "user GOFLAGS -tags: exit 3" 3 "$ADD_RC"
check "user GOFLAGS -tags: reason" 'has "✖ NOT CHECKED — your GOFLAGS setting (-tags=integration) changes what go install builds; the check does not cover it"'
check "user GOFLAGS -tags: go list not started" "" "$(go_call list)"
mk_go; osv_keep 0 "$SPEC_A3"; printf -- '-tags=integration\n' > "$STUBS/go.goflags"
run_add go rsc.io/quote@v1.5.2
check "user GOFLAGS -tags, mode A: exit 3" 3 "$ADD_RC"
check "user GOFLAGS -tags, mode A: get not started" "" "$(go_call get)"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf -- '-modcacherw -mod=mod\n' > "$STUBS/go.goflags"
in_proj go rsc.io/quote
check "user GOFLAGS harmless: exit 0" 0 "$ADD_RC"

# The failure messages of V6.
v6() {  # label message expected-reason [expected-hint]
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
  echo 1 > "$STUBS/go.fail.list"; printf '%s\n' "$2" > "$STUBS/go.err.list"
  in_proj go "${5:-golang.org/x/tools/cmd/stringer}"
  _v6r="$3"; _v6h="${4:-}"
  check "$1: exit 3" 3 "$ADD_RC"
  check "$1: reason" 'line_in "✖ NOT CHECKED — $_v6r" "$ADD_OUT"'
  if [ -n "$_v6h" ]; then check "$1: hint" 'line_in "  $_v6h" "$ADD_OUT"'
  else check "$1: no hint" '! printf "%s\n" "$ADD_OUT" | grep -q "^  this project"'; fi
  assert_not_run osv-scanner
}
HINT_S="this project's go.mod does not require a module that provides golang.org/x/tools/cmd/stringer — go install would fail the same way; name a version (golang.org/x/tools/cmd/stringer@latest) to install it on its own"
v6 "V6 readonly" "$(printf 'go: downloading golang.org/x/text v0.3.0\ncannot find module providing package golang.org/x/tools/cmd/stringer: import lookup disabled by -mod=readonly')" \
  "go could not resolve the tree (exit 1): cannot find module providing package golang.org/x/tools/cmd/stringer: import lookup disabled by -mod=readonly" "$HINT_S"
v6 "V6 no required module" "$(printf 'no required module provides package golang.org/x/tools/cmd/stringer; to add it:\n\tgo get golang.org/x/tools/cmd/stringer')" \
  "go could not resolve the tree (exit 1): no required module provides package golang.org/x/tools/cmd/stringer; to add it:" "$HINT_S"
v6 "V6 replacement folder" "example.invalid/localdep@v0.0.0: replacement directory ../localdep does not exist" \
  "the project replaces example.invalid/localdep with a local folder" "" example.invalid/localdep
v6 "V6 go.mod not found" "go: go.mod file not found in current directory or any parent directory; see 'go help modules'" \
  "go could not resolve the tree (exit 1): go: go.mod file not found in current directory or any parent directory; see 'go help modules'"
v6 "V6 updates needed" "$(printf 'go: updates to go.mod needed; to update it:\n\tgo mod tidy')" \
  "go could not resolve the tree (exit 1): go: updates to go.mod needed; to update it:"
assert_tree_unchanged "$WORK" "$SB/work.before"

echo "--- 15. mode C: no version, outside a project"
for gm in /dev/null ""; do
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$gm" > "$STUBS/go.gomod"
  run_add go -v rsc.io/quote
  check "C '$gm': exit 0" 0 "$ADD_RC"
  check "C '$gm': calls" "env version mod-init get list install" "$(go_verbs)"
  check "C '$gm': get carries @latest" "$(printf 'get\nrsc.io/quote@latest')" "$(argv_of "$(go_call get)")"
  check "C '$gm': list without version" "rsc.io/quote" "$(tail -n 1 "$STUBS/go.argv.$(go_call list)")"
  check "C '$gm': install carries the checked version" "$(printf 'install\n-v\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call install)")"
  check "C '$gm': installing line" 'line_in "→ installing: go install -v rsc.io/quote@v1.5.2" "$ADD_OUT"'
  check "C '$gm': note line" 'line_in "checked rsc.io/quote@latest = v1.5.2; installing exactly that" "$ADD_OUT"'
  check "C '$gm': where line says so" \
    'line_in "no version given and no go.mod in this folder: checked rsc.io/quote@latest in an empty module — that is what will be installed" "$ADD_OUT"'
  check "C '$gm': lock named go.mod" "go.mod" "$(cat "$STUBS"/osv.lockname.*)"
  check_four_everywhere "C '$gm'"
done
mk_go; osv_keep 0 "$SPEC_A3"; printf '/dev/null\n' > "$STUBS/go.gomod"
run_add go ./cmd/tool
check "C local path: exit 3" 3 "$ADD_RC"
check "C local path: reason" 'has "✖ NOT CHECKED — '"'./cmd/tool'"' is not a registry package (git, URL, file and alias installs are not covered)"'
# The unchecked install must be one go accepts (final fix wave B4): outside a
# module go install needs a version; the check read the target as @latest.
mk_go; printf '/dev/null\n' > "$STUBS/go.gomod"; osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2')"
run_add --allow-unchecked go -v rsc.io/quote
check "C allow-unchecked: exit 0" 0 "$ADD_RC"
check "C allow-unchecked: the check did not finish" 'has "the scanner read fewer packages than were resolved"'
check "C allow-unchecked: install carries @latest" "$(printf 'install\n-v\nrsc.io/quote@latest')" "$(argv_of "$(go_call install)")"
mk_go; printf '/dev/null\n' > "$STUBS/go.gomod"; osv_keep 0 "$SPEC_A3"
run_add --allow-unchecked go ./cmd/tool
check "C local path, --allow-unchecked: exit 3" 3 "$ADD_RC"
check "C local path, --allow-unchecked: no install command" 'has "--allow-unchecked does not apply: there is no install command for this request"'
check "C local path, --allow-unchecked: nothing installed" "" "$(go_call install)"
mk_go; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"; osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2')"
in_proj --allow-unchecked go rsc.io/quote
check "B allow-unchecked: exit 0" 0 "$ADD_RC"
check "B allow-unchecked: install keeps the project's form" "$(printf 'install\nrsc.io/quote')" "$(argv_of "$(go_call install)")"

echo "--- 16. -tags"
mk_go; osv_keep 0 "$SPEC_A3"
run_add go -tags x rsc.io/quote@v1.5.2
check "tags A: exit 0" 0 "$ADD_RC"
check "tags A: list argv" "$(printf 'list\n-mod=readonly\n-deps\n-tags\nx\n-f\n%s\nrsc.io/quote' "$TPL")" "$(argv_of "$(go_call list)")"
check "tags A: install argv" "$(printf 'install\n-tags\nx\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call install)")"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
in_proj go -tags=x,y rsc.io/quote
check "tags B: exit 0" 0 "$ADD_RC"
check "tags B: list argv" "$(printf 'list\n-mod=readonly\n-deps\n-tags\nx,y\n-f\n%s\nrsc.io/quote' "$TPL")" "$(argv_of "$(go_call list)")"

echo "--- 17. Go's own advisories"
mk_go; osv_keep 1 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2' '1 rsc.io/sampler v1.3.0' '1 stdlib 1.27.3 GO-2026-0001 9.8')"
run_add go rsc.io/quote@v1.5.2
check "stdlib 9.8: exit 0" 0 "$ADD_RC"
check "stdlib 9.8: clean" 'has "✓ checked and clean — no known vulnerabilities in the tree"'
check "stdlib 9.8: the dim count line" 'line_in "your Go toolchain has 1 known advisories — update Go (not counted here)" "$ADD_OUT"'
check "stdlib 9.8: no 'not covered' line" '! has "is not covered by this check"'
check "stdlib 9.8: installed" '[ -n "$(go_call install)" ]'
mk_go; osv_keep 0 "$SPEC_A3"; echo "go version go1.31.7 linux/amd64" > "$STUBS/go.version.out"
run_add go rsc.io/quote@v1.5.2
check "no stdlib: the line names the stub's go version" 'line_in "the Go toolchain itself (go1.31.7) is not covered by this check" "$ADD_OUT"'
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
echo "go version go1.31.7 linux/amd64" > "$STUBS/go.version.out"
in_proj go rsc.io/quote
check "B: the synthetic go line is the local version" 'sed -n 3p "$STUBS/osv.lock.1" | grep -q -x "go 1.31.7"'
mk_go; osv_keep 0 "$SPEC_A3"; echo "go version devel +abc" > "$STUBS/go.version.out"
run_add go rsc.io/quote@v1.5.2
check "A, unreadable version: exit 3 (the toolchain cannot be compared)" 3 "$ADD_RC"
check "A, unreadable version: reason" 'has "✖ NOT CHECKED — the local Go version could not be read (go version printed: go version devel +abc)"'
check "A, unreadable version: install not run" "" "$(go_call install)"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
echo "go version devel +abc" > "$STUBS/go.version.out"
in_proj go rsc.io/quote
check "B, unreadable version: exit 3" 3 "$ADD_RC"
check "B, unreadable version: reason" 'has "✖ NOT CHECKED — the local Go version could not be read (go version printed: go version devel +abc)"'
assert_not_run osv-scanner
assert_tree_unchanged "$WORK" "$SB/work.before"

echo "--- 18. vendor folder (M1)"
SBP="$(cd "$SB" && pwd -P)"
in_dir() { local d="$1"; shift; cd "$d" && run_add "$@"; cd "$WORK" || exit 1; }
mkproj() {  # dir
  mkdir -p "$1"; cp "$WORK/proj/go.mod" "$WORK/proj/go.sum" "$1/"
}
REASON_V="✖ NOT CHECKED — the project builds from its vendor folder; the check reads the registry, not that folder; not covered"
mkproj "$SBP/pv1"; mkdir -p "$SBP/pv1/vendor"; printf '# rsc.io/quote v1.5.2\n' > "$SBP/pv1/vendor/modules.txt"
mkproj "$SBP/pv2"; mkdir -p "$SBP/pv2/vendor"
for pv in pv1 pv2; do
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$SBP/$pv/go.mod" > "$STUBS/go.gomod"
  in_dir "$SBP/$pv" go rsc.io/quote
  check "vendor $pv: exit 3" 3 "$ADD_RC"
  check "vendor $pv: reason" 'line_in "$REASON_V" "$ADD_OUT"'
  check "vendor $pv: go list not started" "" "$(go_call list)"
  check "vendor $pv: nothing installed" "" "$(go_call install)"
done
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
printf -- '-mod=vendor\n' > "$STUBS/go.goflags"
in_proj go rsc.io/quote
check "GOFLAGS -mod=vendor: exit 3" 3 "$ADD_RC"
check "GOFLAGS -mod=vendor: reason" 'has "✖ NOT CHECKED — your GOFLAGS setting (-mod=vendor) changes what go install builds; the check does not cover it"'

echo "--- 19. the install names the version that was checked (M2)"
for q in latest upgrade patch v1 master 5a1f1b2; do
  mk_go; osv_keep 0 "$SPEC_A3"
  run_add go "rsc.io/quote@$q"
  check "query @$q: exit 0" 0 "$ADD_RC"
  check "query @$q: get keeps the query" "$(printf 'get\nrsc.io/quote@%s' "$q")" "$(argv_of "$(go_call get)")"
  check "query @$q: install pinned" "$(printf 'install\nrsc.io/quote@v1.5.2')" "$(argv_of "$(go_call install)")"
  check "query @$q: note" 'line_in "checked rsc.io/quote@$q = v1.5.2; installing exactly that" "$ADD_OUT"'
done
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
check "exact version: no note" '! has "installing exactly that"'
# The resolved version is not a plain module version: not checked.
mk_go; osv_keep 0 "$SPEC_A3"
sed 's/^rsc.io\/quote rsc.io\/quote v1.5.2 /rsc.io\/quote rsc.io\/quote v1.5 /' "$SB/list-quote.txt" > "$STUBS/go.list.out"
sed 's/rsc.io\/quote v1.5.2/rsc.io\/quote v1.5/' "$HG_FIX/go-quote.mod.txt" > "$STUBS/go.getmod"
run_add go rsc.io/quote@latest
check "unreadable resolved version: the list names v1.5" 'grep -q "^rsc.io/quote rsc.io/quote v1.5 " "$STUBS/go.list.out"'
check "unreadable resolved version: exit 3" 3 "$ADD_RC"
check "unreadable resolved version: reason" 'has "✖ NOT CHECKED — the version go get chose for rsc.io/quote could not be read"'
check "unreadable resolved version: nothing installed" "" "$(go_call install)"
# --allow-unchecked after a check that could not finish keeps what was typed.
mk_go; osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2')"
run_add --allow-unchecked go -v rsc.io/quote@latest
check "allow-unchecked @latest: exit 0" 0 "$ADD_RC"
check "allow-unchecked @latest: scanner short" 'has "the scanner read fewer packages than were resolved (2 of 3)"'
check "allow-unchecked @latest: install keeps the typed query" "$(printf 'install\n-v\nrsc.io/quote@latest')" "$(argv_of "$(go_call install)")"
# Mode C with two targets.
mk_go; printf '/dev/null\n' > "$STUBS/go.gomod"
osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2' '1 rsc.io/sampler v1.3.0' \
                   "2 $XTEXT" '2 rsc.io/quote v1.5.2' '2 rsc.io/sampler v1.3.0')"
run_add go -x rsc.io/quote rsc.io/sampler
check "C two: exit 0" 0 "$ADD_RC"
check "C two: gets" "$(printf 'get\nrsc.io/quote@latest\nget\nrsc.io/sampler@latest')" \
  "$(argv_of "$(go_calls get | sed -n 1p)"; argv_of "$(go_calls get | sed -n 2p)")"
check "C two: install pinned, flag kept" "$(printf 'install\n-x\nrsc.io/quote@v1.5.2\nrsc.io/sampler@v1.3.0')" "$(argv_of "$(go_call install)")"
check "C two: first note" 'line_in "checked rsc.io/quote@latest = v1.5.2; installing exactly that" "$ADD_OUT"'
check "C two: second note" 'line_in "checked rsc.io/sampler@latest = v1.3.0; installing exactly that" "$ADD_OUT"'
check "C two: where line" 'line_in "no version given and no go.mod in this folder: checked rsc.io/quote@latest, rsc.io/sampler@latest in an empty module — that is what will be installed" "$ADD_OUT"'

echo "--- 20. a newer Go asked for: the install would switch toolchains (M3)"
HINT_T="update Go, then repeat"
tc_b() {  # label modjson expected-reason [hint]
  mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
  printf '%s\n' "$2" > "$STUBS/go.modjson"
  in_proj go rsc.io/quote
  _tcr="$3"; _tch="${4:-}"
  if [ -z "$_tcr" ]; then check "$1: exit 0" 0 "$ADD_RC"; return 0; fi
  check "$1: exit 3" 3 "$ADD_RC"
  check "$1: reason" 'line_in "✖ NOT CHECKED — $_tcr" "$ADD_OUT"'
  if [ -n "$_tch" ]; then check "$1: hint" 'line_in "  $_tch" "$ADD_OUT"'; fi
  check "$1: go list not started" "" "$(go_call list)"
  check "$1: nothing installed" "" "$(go_call install)"
}
tc_b "B go 1.99" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.99"}' \
  "this project asks for Go 1.99 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_b "B toolchain go1.28rc1" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.21","Toolchain":"go1.28rc1"}' \
  "this project asks for Go 1.28rc1 (toolchain line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_b "B go 1.27.4" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.27.4"}' \
  "this project asks for Go 1.27.4 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_b "B go 1.27 (older)" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.27"}' ""
tc_b "B go 1.27rc1 (older)" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.27rc1"}' ""
tc_b "B toolchain equal" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.21","Toolchain":"go1.27.3"}' ""
tc_b "B no go line" '{"Module":{"Path":"example.invalid/proj"}}' ""
tc_b "B go not comparable" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.x"}' \
  "the Go version this project asks for (go line: 1.x) could not be compared with the local Go (1.27.3)"
tc_b "B toolchain default" '{"Module":{"Path":"example.invalid/proj"},"Go":"1.21","Toolchain":"default"}' \
  "the Go version this project asks for (toolchain line: default) could not be compared with the local Go (1.27.3)"
tc_b "B go not a string" '{"Module":{"Path":"example.invalid/proj"},"Go":121}' \
  "the Go version this project asks for (go line: ?) could not be compared with the local Go (1.27.3)"
# Modes A and C: the target module's own go.mod, from the check's download.
tc_a() {  # label depmod expected-reason [hint] [target]
  mk_go; osv_keep 0 "$SPEC_A3"
  if [ "$2" = NODL ]; then : > "$STUBS/go.nodl"; else printf "$2" > "$STUBS/go.depmod"; fi
  [ -n "${5:-}" ] && printf '/dev/null\n' > "$STUBS/go.gomod"
  run_add go "${5:-rsc.io/quote@v1.5.2}"
  _tcr="$3"; _tch="${4:-}"
  if [ -z "$_tcr" ]; then check "$1: exit 0" 0 "$ADD_RC"; return 0; fi
  check "$1: exit 3" 3 "$ADD_RC"
  check "$1: reason" 'line_in "✖ NOT CHECKED — $_tcr" "$ADD_OUT"'
  if [ -n "$_tch" ]; then check "$1: hint" 'line_in "  $_tch" "$ADD_OUT"'; fi
  check "$1: nothing installed" "" "$(go_call install)"
  assert_not_run osv-scanner
}
tc_a "A target go 1.30" 'module rsc.io/quote\n\ngo 1.30\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.30 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target toolchain" 'module rsc.io/quote\n\ngo 1.21\n\ntoolchain go1.29.1\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.29.1 (toolchain line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target CRLF go 1.30" 'module rsc.io/quote\r\n\r\ngo 1.30\r\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.30 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target older" 'module rsc.io/quote\n\ngo 1.21\n\ntoolchain go1.22.0\n' ""
tc_a "A target no go line" 'module rsc.io/quote\n' ""
tc_a "A target two go lines" 'module rsc.io/quote\n\ngo 1.21\ngo 1.22\n' \
  "the Go version rsc.io/quote@v1.5.2 asks for (go line: ?) could not be compared with the local Go (1.27.3)"
tc_a "A target go line not comparable" 'module rsc.io/quote\n\ngo 1.21 extra\n' \
  "the Go version rsc.io/quote@v1.5.2 asks for (go line: ?) could not be compared with the local Go (1.27.3)"
# A trailing // comment is not part of the value (golang.org/x/tools writes
# "go 1.22.0 // => default GODEBUG has gotypesalias=0").
tc_a "A target go line with a comment, older" 'module rsc.io/quote\n\ngo 1.22.0 // => default GODEBUG has gotypesalias=0\n' ""
tc_a "A target go line with a comment, newer" 'module rsc.io/quote\n\ngo 1.30 // => default GODEBUG has gotypesalias=0\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.30 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target go line, comment without a blank" 'module rsc.io/quote\n\ngo 1.30// note \t\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.30 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target toolchain line with a comment" 'module rsc.io/quote\n\ngo 1.21\n\ntoolchain go1.29.1 // pinned\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.29.1 (toolchain line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T"
tc_a "A target toolchain older with a comment" 'module rsc.io/quote\n\ngo 1.21\ntoolchain go1.22.0 // pinned\n' ""
tc_a "A target go line holding only a comment" 'module rsc.io/quote\n\ngo // 1.22\n' \
  "the Go version rsc.io/quote@v1.5.2 asks for (go line: ?) could not be compared with the local Go (1.27.3)"
tc_a "A target go line, two values and a comment" 'module rsc.io/quote\n\ngo 1.21 extra // c\n' \
  "the Go version rsc.io/quote@v1.5.2 asks for (go line: ?) could not be compared with the local Go (1.27.3)"
tc_a "A target toolchain line holding only a comment" 'module rsc.io/quote\n\ngo 1.21\ntoolchain // go1.22.0\n' \
  "the Go version rsc.io/quote@v1.5.2 asks for (toolchain line: ?) could not be compared with the local Go (1.27.3)"
tc_a "A target go.mod not downloaded" NODL \
  "the go.mod of rsc.io/quote@v1.5.2 could not be read from the check's download"
tc_a "C target go 1.30" 'module rsc.io/quote\n\ngo 1.30\n' \
  "rsc.io/quote@v1.5.2 asks for Go 1.30 (go line); the local Go is 1.27.3; the install would switch toolchains, which the check does not cover" "$HINT_T" rsc.io/quote
# The comparison itself, and the cache spelling, on the resolver alone.
cmpv() { ( . "$SB/bin/add-gate.sh"; . "$RES"; rc=0; _hgr_go_newer "$1" "$2" || rc=$?; printf '%s' "$rc" ); }
check "newer: 1.23rc1 > go1.22.3" 0 "$(cmpv 1.23rc1 go1.22.3)"
check "newer: go1.22 < 1.22.3" 1 "$(cmpv go1.22 1.22.3)"
check "newer: 1.22.0 > 1.22rc2" 0 "$(cmpv 1.22.0 1.22rc2)"
check "newer: 1.22rc2 > 1.22rc1" 0 "$(cmpv 1.22rc2 1.22rc1)"
check "newer: 1.22rc1 > 1.22beta3" 0 "$(cmpv 1.22rc1 1.22beta3)"
check "newer: 1.22.3 = go1.22.3" 1 "$(cmpv 1.22.3 go1.22.3)"
check "newer: 1.10 > 1.9.9" 0 "$(cmpv 1.10 1.9.9)"
check "newer: 2.0 > 1.99.99" 0 "$(cmpv 2.0 1.99.99)"
for bad in 1 1.x 1.22.3.4 go 1.22-rc1 ' 1.22' 1.22rc 1.22.3rc1; do
  check "newer: '$bad' cannot be compared" 2 "$(cmpv "$bad" 1.22)"
done
check "cache spelling of a module path" 'github.com/!burnt!sushi/toml' "$( . "$SB/bin/add-gate.sh"; . "$RES"; _hgr_go_esc github.com/BurntSushi/toml )"

echo "--- 21. go list lines the parser refuses (L1, L2 and the rest)"
parse_bad() {  # label line…
  local l="$1"; shift
  mk_go; osv_keep 0 "$SPEC_A3"
  { cat "$SB/list-quote.txt"; printf '%s\n' "$@"; } > "$STUBS/go.list.out"
  run_add go rsc.io/quote@v1.5.2
  check "parser $l: exit 3" 3 "$ADD_RC"
  check "parser $l: reason" 'has "✖ NOT CHECKED — the output of go list could not be read"'
  assert_not_run osv-scanner
}
parse_bad "no module, dot in the first element (L1)" 'example.com/evil '
parse_bad "module path without a dot (L2)" 'fmtx stdlib v1.0.0 main=false'
parse_bad "replace to a path without a dot" 'rsc.io/quote/x rsc.io/quote v1.5.2 main=false replace=local v1.0.0'
parse_bad "bad version" 'example.com/m/p example.com/m 1.0.0 main=false'
parse_bad "two versions of one module" 'rsc.io/sampler/x rsc.io/sampler v1.3.1 main=false'
parse_bad "five fields" 'example.com/m/p example.com/m v1.0.0 main=false extra'
parse_bad "three fields" 'example.com/m/p example.com/m v1.0.0'
parse_bad "CR at the end" "$(printf 'example.com/m/p example.com/m v1.0.0 main=false\r')"
parse_bad "two modules replaced by one" \
  'a.example/x/p a.example/x v1.0.0 main=false replace=c.example/z v1.0.0' \
  'b.example/y/p b.example/y v1.0.0 main=false replace=c.example/z v1.0.0'
parse_bad "a replace onto a module also built as itself" \
  'a.example/x/p a.example/x v1.0.0 main=false replace=rsc.io/sampler v1.3.0'
mk_go; osv_keep 0 "$SPEC_A3"
{ cat "$SB/list-quote.txt"; printf 'fmt \nunicode/utf8 \n'; } > "$STUBS/go.list.out"
run_add go rsc.io/quote@v1.5.2
check "parser: standard library lines are dropped" 0 "$ADD_RC"
# Mode A: a replaced module in the empty module is refused.
mk_go; osv_keep 0 "$SPEC_A3"
sed 's/^rsc.io\/sampler rsc.io\/sampler v1.3.0 main=false$/rsc.io\/sampler rsc.io\/sampler v1.3.0 main=false replace=rsc.io\/sampler v1.3.1/' \
  "$SB/list-quote.txt" > "$STUBS/go.list.out"
run_add go rsc.io/quote@v1.5.2
check "A replaced module: the list did hold a replace" 'grep -q "replace=rsc.io/sampler v1.3.1" "$STUBS/go.list.out"'
check "A replaced module: exit 3" 3 "$ADD_RC"
check "A replaced module: reason" 'has "✖ NOT CHECKED — internal: go list reported a replaced module in the empty module"'
assert_not_run osv-scanner

echo "--- 22. mode B: scanner short, go.mod / go.sum links, no go.sum"
mk_go; osv_keep 0 "$(spec "1 $XTEXT" '1 rsc.io/quote v1.5.2')"; printf '%s\n' "$WORK/proj/go.mod" > "$STUBS/go.gomod"
in_proj go rsc.io/quote
check "B scanner short: exit 3" 3 "$ADD_RC"
check "B scanner short: reason" 'has "✖ NOT CHECKED — the scanner read fewer packages than were resolved (2 of 3)"'
check "B scanner short: nothing installed" "" "$(go_call install)"
mkdir -p "$SBP/pl1" "$SBP/pl2" "$SBP/pn"
cp "$WORK/proj/go.mod" "$SBP/pl1/real.mod"; ln -s real.mod "$SBP/pl1/go.mod"; cp "$WORK/proj/go.sum" "$SBP/pl1/"
cp "$WORK/proj/go.mod" "$SBP/pl2/"; cp "$WORK/proj/go.sum" "$SBP/pl2/real.sum"; ln -s real.sum "$SBP/pl2/go.sum"
cp "$WORK/proj/go.mod" "$SBP/pn/"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$SBP/pl1/go.mod" > "$STUBS/go.gomod"
in_dir "$SBP/pl1" go rsc.io/quote
check "go.mod a link: exit 3" 3 "$ADD_RC"
check "go.mod a link: reason" 'has "✖ NOT CHECKED — the go.mod go reported ("'
check "go.mod a link: go list not started" "" "$(go_call list)"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$SBP/pl2/go.mod" > "$STUBS/go.gomod"
in_dir "$SBP/pl2" go rsc.io/quote
check "go.sum a link: exit 3" 3 "$ADD_RC"
check "go.sum a link: reason" "has \"✖ NOT CHECKED — this project's go.sum (\""
check "go.sum a link: go list not started" "" "$(go_call list)"
mk_go; osv_keep 0 "$SPEC_A3"; printf '%s\n' "$SBP/pn/go.mod" > "$STUBS/go.gomod"
in_dir "$SBP/pn" go rsc.io/quote
check "no go.sum: exit 0" 0 "$ADD_RC"
check "no go.sum: the copy holds go.mod only" "go.mod" "$(cat "$STUBS/go.ls.$(go_call list)")"
check "no go.sum: none appeared in the project" '[ ! -e "$SBP/pn/go.sum" ]'

echo "--- 23. go env, and the label of a refused request"
for nl in 2 4 0; do
  mk_go; osv_keep 0 "$SPEC_A3"
  : > "$STUBS/go.envout"
  k=0; while [ "$k" -lt "$nl" ]; do echo "x$k" >> "$STUBS/go.envout"; k=$((k + 1)); done
  run_add go rsc.io/quote
  check "go env $nl lines: exit 3" 3 "$ADD_RC"
  check "go env $nl lines: reason" 'has "✖ NOT CHECKED — the output of go env could not be read"'
  check "go env $nl lines: only env ran" "env" "$(go_verbs)"
done
mk_go; run_add go -foo rsc.io/quote@v1.5.2
check "label on a refusal: exit 3" 3 "$ADD_RC"
check "label on a refusal: the checking line names the package" \
  'line_in "hiveguard add: checking rsc.io/quote@v1.5.2 (go) before installing" "$ADD_OUT"'
mk_go; run_add go -tags x ./cmd/x@v1.0.0
check "label on a refusal, local path: exit 3" 3 "$ADD_RC"
check "label on a refusal, local path: names it, not the flag" 'line_in "hiveguard add: checking ./cmd/x@v1.0.0 (go) before installing" "$ADD_OUT"'
mk_go; run_add go https://rsc.io/quote
check "no label for a URL (not a readable word)" '! has "hiveguard add: checking"'
mk_go; run_add go 'a b*'
check "no label for an unreadable word" '! has "hiveguard add: checking"'

echo "--- 24. hiveguard's list of compromised packages (design 16.6 c)"
# Ecosystem go: module paths exactly, a leading v dropped on both sides; the
# require lines of the go.mod the scanner reads.
GOCAT="$SB/gocat"; mkdir -p "$GOCAT"; export HIVEGUARD_COMPROMISED="$GOCAT"
gocat() {  # module version…
  local p="$1"; shift
  jq -n --arg p "$p" '{schema_version: "0.2.0", entries: [{id: "x", ecosystem: "go", package: $p, versions: $ARGS.positional}]}' --args "$@" > "$GOCAT/a.json"
}
GO_NOTE="note: hiveguard compared the checked versions with its list of compromised packages (1 entry for Go in $GOCAT: 1 own file)"
gocat rsc.io/sampler v1.3.0
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
check "cat: a dependency listed → exit 1" 1 "$ADD_RC"
check "cat: the hit line" "line_in \"  ✖ rsc.io/sampler@v1.3.0 is on hiveguard's list of compromised packages ($GOCAT/a.json)\" \"\$ADD_OUT\""
check "cat: the note" 'line_in "$GO_NOTE" "$ADD_OUT"'
check "cat: install not run" "" "$(go_call install)"
gocat golang.org/x/text 0.0.0-20170915032832-14c0d48ead0c
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
check "cat: the catalogue without v, go.mod with v → exit 1" 1 "$ADD_RC"
gocat RSC.io/quote '*'
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
check "cat: module paths are exact (RSC.io is not rsc.io) → exit 0" 0 "$ADD_RC"
check "cat: … the note" 'line_in "$GO_NOTE" "$ADD_OUT"'
gocat rsc.io/quote '*'
mk_go; osv_keep 0 "$SPEC_A3"
run_add go rsc.io/quote@v1.5.2
check "cat: \"*\" → exit 1" 1 "$ADD_RC"
unset HIVEGUARD_COMPROMISED
assert_tree_unchanged "$WORK" "$SB/work.before"

add_done
