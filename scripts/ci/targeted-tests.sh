#!/bin/bash
# targeted-tests.sh — the fast daily test path (docs/ci/CI_MODES.md). Finds the KalsmritikoshTests suites that
# reference what changed, and prints them or runs only them. It is NOT release evidence: a frozen candidate always
# gets the full run (.github/workflows/build-and-guard.yml, mode "full").
#
# How suites are chosen (grep, no compiler):
#   * a changed test file selects every suite it declares;
#   * a changed Swift file elsewhere contributes its file name, every top-level type it declares (struct/class/enum/
#     actor/protocol; nested names like Kind or Record are too common to grep) and the types it extends (common system
#     types excepted); every test file that names one of them as a whole word selects its suites;
#   * any other changed file (fixture, catalogue, JSON …) contributes its base name (6+ characters);
#   * project, build-setting and test-runner changes need the full run (exit 3; --force selects nothing extra and
#     carries on with what the grep found).
#
# usage: scripts/ci/targeted-tests.sh [--base <ref>] [--worktree] [--files <f>...] [--run] [--derived <path>]
#                                     [--runsometests] [--force] [--max <n>]
#   --base <ref>     compare <ref>...HEAD (default origin/main; falls back to main)
#   --worktree       also include uncommitted and untracked changes
#   --files f...     use these paths instead of git (must be last)
#   --runsometests   print the list as JSON for the Xcode MCP RunSomeTests tool instead of one suite per line
#   --run            build for testing (unless --derived already holds products), then run only the selected suites
#                    with test-without-building and check the result bundle (zero executed or any failure fails)
#   --derived <path> derived data to build into / reuse (default build/targeted/derived)
#   --max <n>        more than n suites means the change is wide: exit 3 unless --force (default 300)
# exit: 0 ok (or nothing to test), 1 failure, 2 usage, 3 the full run is needed
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 2

BASE="origin/main"; WORKTREE=0; RUN=0; JSON=0; FORCE=0; MAX=300
DERIVED="build/targeted/derived"; FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --worktree) WORKTREE=1; shift ;;
    --run) RUN=1; shift ;;
    --derived) DERIVED="$2"; shift 2 ;;
    --runsometests) JSON=1; shift ;;
    --force) FORCE=1; shift ;;
    --max) MAX="$2"; shift 2 ;;
    --files) shift; FILES=("$@"); break ;;
    -h|--help) sed -n '2,27p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

WORK="build/targeted"
mkdir -p "$WORK"
CHANGED="$WORK/changed.txt"
if [ "${#FILES[@]}" -gt 0 ]; then
  printf '%s\n' "${FILES[@]}" > "$CHANGED"
else
  git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null || BASE=main
  git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null || { echo "base ref not found: $BASE" >&2; exit 2; }
  git diff --name-only --diff-filter=ACMR "$BASE...HEAD" > "$CHANGED"
  if [ "$WORKTREE" = 1 ]; then
    git diff --name-only --diff-filter=ACMR HEAD >> "$CHANGED"
    git ls-files --others --exclude-standard >> "$CHANGED"
  fi
  sort -u -o "$CHANGED" "$CHANGED"
fi
if [ "${#FILES[@]}" -gt 0 ]; then FROM="the --files list"; else FROM="$BASE...HEAD"; fi
echo "changed files: $(grep -c . "$CHANGED" || true) (from $FROM)" >&2

# Full-run triggers: the project, build settings, the test runner and its floors.
WIDE="$(grep -E '\.xcodeproj/|\.xcconfig$|\.entitlements$|\.xctestplan$|^ci/run-tests-batched\.sh$|^ci/test-baseline\.json$' "$CHANGED" || true)"

ENUM="$WORK/tests.json"
rm -f "$ENUM"   # only this run's enumeration filters the selection (a stale one could hide new suites)
COMMON=(-project Kalsmritikosh.xcodeproj -scheme Kalsmritikosh -configuration Debug
        -destination 'platform=macOS' -derivedDataPath "$DERIVED" -skipMacroValidation)
[ "${KALS_SIGNED:-0}" = 1 ] || COMMON+=(CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO)
if [ "$RUN" = 1 ]; then
  if ! ls "$DERIVED"/Build/Products/*.xctestrun >/dev/null 2>&1; then
    echo "== build-for-testing ($DERIVED)" >&2
    xcodebuild "${COMMON[@]}" build-for-testing > "$WORK/build-for-testing.log" 2>&1 \
      || { tail -40 "$WORK/build-for-testing.log" >&2; echo "::error::build-for-testing failed" >&2; exit 1; }
  fi
  xcodebuild "${COMMON[@]}" test-without-building -enumerate-tests -test-enumeration-style flat \
    -test-enumeration-format json -test-enumeration-output-path "$ENUM" > "$WORK/enumerate.log" 2>&1 \
    || { tail -40 "$WORK/enumerate.log" >&2; echo "::error::test enumeration failed" >&2; exit 1; }
fi

SUITES="$WORK/suites.txt"
python3 - "$CHANGED" "$ENUM" "$SUITES" <<'PY'
import json, os, re, sys
changed_path, enum_path, out_path = sys.argv[1:4]
changed = [l.strip() for l in open(changed_path) if l.strip()]
TEST_DIR = "KalsmritikoshTests"
SKIP_EXT = {"String", "Array", "Dictionary", "Set", "Date", "URL", "Data", "Int", "Double", "Float", "Bool",
            "Optional", "Collection", "Sequence", "Character", "Substring", "View", "Color", "Text", "Font", "Image",
            "CGFloat", "CGRect", "CGSize", "CGPoint", "UTType", "Bundle", "FileManager", "Locale", "Calendar",
            "Notification", "NSAttributedString", "AttributedString", "JSONEncoder", "JSONDecoder", "Error",
            "Result", "Task", "Binding", "Scene", "App", "Comparable", "Equatable", "Hashable", "Codable"}
decl = re.compile(r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|fileprivate|private|final|open|nonisolated|"
                  r"indirect|package)\s+)*(struct|class|enum|actor|protocol|extension)\s+([A-Za-z_][A-Za-z0-9_.]*)",
                  re.M)
top = re.compile(r"^(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|fileprivate|private|final|nonisolated)\s+)*"
                 r"(?:struct|class|enum|actor)\s+([A-Za-z_][A-Za-z0-9_]*)([^{\n]*)", re.M)

def read(p):
    try:
        return open(p, encoding="utf-8", errors="replace").read()
    except OSError:
        return ""

def suites_in(path, text):
    out = []
    for m in top.finditer(text):
        name, rest = m.group(1), m.group(2)
        before = text[max(0, m.start() - 400):m.start()]
        if name.endswith(("Tests", "Test")) or "XCTestCase" in rest or "@Suite" in before.split("\n}")[-1]:
            out.append(name)
    return out

test_files = [os.path.join(TEST_DIR, f) for f in sorted(os.listdir(TEST_DIR)) if f.endswith(".swift")]
test_text = {p: read(p) for p in test_files}
idents, direct = set(), set()
for p in changed:
    if p.startswith(TEST_DIR + "/") and p.endswith(".swift"):
        direct.add(p); continue
    if p.startswith(("docs/", "release/", ".github/", "scripts/", "ci/", "Marketing/", "Legal/")):
        continue
    stem = os.path.splitext(os.path.basename(p))[0]
    if p.endswith(".swift"):
        idents.add(stem.split("+")[0])
        for kind, name in decl.findall(read(p)):
            name = name.split(".")[-1] if kind != "extension" else name.split(".")[0]
            if kind == "extension" and name in SKIP_EXT:
                continue
            idents.add(name)
    elif len(stem) >= 6:
        idents.add(stem)
idents = {i for i in idents if len(i) >= 3}
hit_files = set(direct)
if idents:
    word = re.compile(r"(?<![A-Za-z0-9_])(?:" + "|".join(sorted(map(re.escape, idents), key=len, reverse=True)) +
                      r")(?![A-Za-z0-9_])")
    for p, t in test_text.items():
        if word.search(t):
            hit_files.add(p)
suites = set()
for p in hit_files:
    for s in suites_in(p, test_text.get(p) or read(p)):
        suites.add(f"{TEST_DIR}/{s}")
if os.path.isfile(enum_path):
    d = json.load(open(enum_path))
    known = {"/".join(t["identifier"].split("/")[:2]) for v in d["values"]
             for t in v["enabledTests"] + v.get("disabledTests", [])}
    suites &= known
open(out_path, "w").write("".join(s + "\n" for s in sorted(suites)))
print(f"identifiers: {len(idents)} · test files: {len(hit_files)} · suites: {len(suites)}", file=sys.stderr)
PY
[ $? -eq 0 ] || { echo "::error::could not select the suites" >&2; exit 1; }
COUNT="$(grep -c . "$SUITES" || true)"

if [ -n "$WIDE" ] || [ "$COUNT" -gt "$MAX" ]; then
  why="${WIDE:+project/test-runner files changed: $(echo "$WIDE" | tr '\n' ' ')}"
  [ "$COUNT" -gt "$MAX" ] && why="$why${why:+; }$COUNT suites selected (more than $MAX)"
  if [ "$FORCE" = 0 ]; then
    echo "::error::this change needs the full run ($why). Run the full mode, or pass --force to run the selection anyway." >&2
    exit 3
  fi
  echo "::warning::full run recommended ($why); --force given, running the selection only" >&2
fi

if [ "$RUN" = 0 ]; then
  if [ "$JSON" = 1 ]; then
    python3 -c 'import json,sys; print(json.dumps([{"targetName": l.split("/")[0], "testIdentifier": l.split("/",1)[1]} for l in open(sys.argv[1]) if l.strip()], indent=1))' "$SUITES"
  else
    cat "$SUITES"
  fi
  exit 0
fi

if [ "$COUNT" -eq 0 ]; then
  echo "No test suite references the changed files; nothing to run (the guards still apply)." >&2
  exit 0
fi
args=()
while IFS= read -r s; do [ -n "$s" ] && args+=("-only-testing:$s"); done < "$SUITES"
OUT="$WORK/Targeted.xcresult"
rm -rf "$OUT"
echo "== running $COUNT suite(s)" >&2
# -parallel-testing-enabled NO for the same reason as ci/run-tests-batched.sh (two host clones ran every test twice).
xcodebuild "${COMMON[@]}" test-without-building -parallel-testing-enabled NO "${args[@]}" \
  -resultBundlePath "$OUT" > "$WORK/test.log" 2>&1
rc=$?
xcrun xcresulttool get test-results summary --path "$OUT" --format json 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    print("::error::no readable result bundle"); sys.exit(1)
ex = int(d.get("passedTests", 0)) + int(d.get("failedTests", 0)) + int(d.get("expectedFailures", 0))
print("targeted: result=%s executed=%d passed=%s failed=%s skipped=%s" % (d.get("result"), ex, d.get("passedTests", 0),
      d.get("failedTests", 0), d.get("skippedTests", 0)))
sys.exit(0 if ex > 0 and int(d.get("failedTests", 0)) == 0 and d.get("result") == "Passed" else 1)
' || rc=1
[ "$rc" = 0 ] || grep -E "Test case .*' failed|hung before|Restarting after" "$WORK/test.log" | sort -u | head -40 >&2
exit $rc
