#!/usr/bin/env bash
# End-to-end test for pm / git-begin / git-finish.
# Everything happens under /tmp/opencode/pm-test; no real project is touched.
set -uo pipefail

TOOL=$(cd "$(dirname "$0")/.." && pwd)
WORK=${PM_TEST_ROOT:-/tmp/opencode/pm-test}
PARENT=$(dirname "$WORK")
PASS=0; FAIL=0

ok()    { printf '  \033[32mok\033[0m   %s\n' "$1"; PASS=$((PASS+1)); }
bad()   { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }
has()   { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else bad "$1"; fi; }
hasnt() { if printf '%s' "$2" | grep -qF -- "$3"; then bad "$1"; else ok "$1"; fi; }
eq()    { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got: $2, want: $3)"; fi; }
section(){ printf '\n== %s ==\n' "$1"; }

export PATH="$TOOL/bin:$PATH"
export PM_NO_MODEL=1     # tests never hit the network
export PM_SKIP_INDEX=1   # deterministic tests; the index build has its own check
unset PM_API_KEY PM_API_KEY_FROM PM_API_BASE PM_MODEL PM_LANG PM_DESC_THRESHOLD PM_UPDATE

rm -rf "$WORK" "${PARENT}/$(basename "$WORK")-wt"
mkdir -p "$WORK" || exit 1
cd "$WORK" || exit 1
git init -q -b main .
git config user.email test@example.com
git config user.name tester

mkdir -p src/core src/utils scripts
cat > src/core/scheduler.py <<'EOF'
#!/usr/bin/env python3
def main():
    return 0
EOF
cat > src/core/state.py <<'EOF'
STATE = {}
EOF
cat > src/utils/text.py <<'EOF'
def clean(s):
    return s.strip()
EOF
cat > scripts/deploy.sh <<'EOF'
#!/usr/bin/env bash
echo deploy
EOF
printf '# Demo project\n\nWe build a demo.\n' > README.md

# --------------------------------------------------------------------------
section "pm init"
out=$(pm init . 2>&1)
for f in project.json state.json structure.json roles.json features.json milestones.json; do
  if [ -f ".pm/$f" ]; then ok ".pm/$f created"; else bad ".pm/$f created"; fi
done
has ".env template created" "$(cat .env)" "PM_MODEL="
has ".gitignore ignores .env" "$(cat .gitignore)" ".env"
mkdir -p nested/deeper
pm init nested/deeper >/dev/null 2>&1
if [ ! -d nested/.pm ] && [ ! -d nested/deeper/.pm ]; then
  ok "init from a subdirectory writes no nested .pm"
else
  bad "init from a subdirectory writes no nested .pm"
fi
has "project records its language" "$(cat .pm/project.json)" '"lang": "zh"'
pm init . --name "Renamed Project" >/dev/null 2>&1
eq "init --name renames the project" \
   "$(python3 -c 'import json;print(json.load(open(".pm/project.json"))["name"])')" "Renamed Project"
has "state block uses the new name" "$(pm show --brief)" "Renamed Project"
pm init . --name "pm-test" >/dev/null 2>&1
has "README points at .pm" "$(cat README.md)" "pm:begin"
has "init mentions missing key" "$out" "PM_API_KEY"

section "pm show / tree"
brief=$(pm show --brief)
has "state block has project_state" "$brief" "<project_state"
has "state block lists structure" "$brief" "src/"
has "state block warns about missing baseline" "$brief" "基线未建立"
tree=$(pm tree)
has "tree lists src" "$tree" "src/"
has "tree lists core" "$tree" "core/"
has "tree marks core script" "$tree" "★ scheduler.py"
if printf '%s' "$tree" | grep -qE 'src/.*\([0-9]+\)'; then
  ok "tree shows per-directory counts"
else
  bad "tree shows per-directory counts"
fi
json=$(pm show --json)
has "show --json is json" "$json" '"project"'

# --------------------------------------------------------------------------
section "README is never overwritten"
cat > README.md <<'EOF'
# Demo project

This paragraph must survive.

## Usage

Run it.
EOF
before=$(cp README.md "$WORK/readme.orig" && echo saved)
pm init . >/dev/null 2>&1
txt=$(cat README.md)
has "original paragraph kept" "$txt" "This paragraph must survive."
has "usage section kept" "$txt" "## Usage"
eq "marker appears once" "$(grep -c 'pm:begin' README.md)" "1"
if python3 - "$WORK/readme.orig" README.md <<'PY'
import sys
orig = [l for l in open(sys.argv[1], encoding="utf-8").read().splitlines() if l.strip()]
now = open(sys.argv[2], encoding="utf-8").read().splitlines()
it = iter(now)
missing = [l for l in orig if l not in it]
sys.exit(0 if not missing else 1)
PY
then ok "every original line kept in order"; else bad "every original line kept in order"; fi
pm init . >/dev/null 2>&1
eq "re-init does not duplicate" "$(grep -c 'pm:begin' README.md)" "1"

# --------------------------------------------------------------------------
section "git-begin"
git add -A >/dev/null 2>&1
git commit -qm "chore: initial"
printf '\nPM_LANG=en\n' >> .env
out=$(git-begin "add push feature" --branch feat/push 2>&1)
WT=$(printf '%s\n' "$out" | sed -n 's/^工作目录: //p')
if [ -n "$WT" ] && [ -d "$WT" ]; then ok "worktree created"; else bad "worktree created"; fi
has "begin prints project_state" "$out" "<project_state"
has "begin registers a task" "$out" "add push feature"
has "begin shows the task branch" "$out" "feat/push"
if [ -f "$WT/.env" ]; then bad "worktree has no own .env"; else ok "worktree has no own .env"; fi
has "worktree .env falls back to primary" "$(cd "$WT" && pm show --brief)" "milestones"
if ls "$WT"/.pm/tasks/feat-push.json >/dev/null 2>&1; then ok "task file in worktree"; else bad "task file in worktree"; fi
hasnt "task file carries no task number" "$(cat "$WT/.pm/tasks/feat-push.json")" '"id"'
eq "task status is doing" \
   "$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["status"])' "$WT/.pm/tasks/feat-push.json")" \
   "doing"

# --------------------------------------------------------------------------
section "git-finish (merge, delete, push without origin)"
cd "$WT" || exit 1
printf 'PUSH = True\n' >> src/core/scheduler.py
printf 'NEW = 1\n' > src/utils/new.py
out=$(git-finish "feat: add push" --merge --delete --push --pm-note "wired the push flag" 2>&1)
rc=$?
eq "finish exit code" "$rc" "0"
has "finish runs pm update" "$out" "pm: 更新项目状态"
has "finish runs pm compress" "$out" "pm: 检查是否需要压缩"
has "finish skips push without origin" "$out" "跳过推送"
has "finish reports commit" "$out" "已提交"
if [ -d "$WT" ]; then bad "worktree removed"; else ok "worktree removed"; fi
cd "$WORK" || exit 1
if git show-ref --verify -q refs/heads/feat/push; then bad "branch deleted"; else ok "branch deleted"; fi
eq "base has two commits" "$(git rev-list --count HEAD)" "2"
eq "base worktree clean" "$(git status --porcelain | wc -l | tr -d ' ')" "0"
if [ -f src/utils/new.py ]; then ok "new file merged"; else bad "new file merged"; fi
eq "task is done" \
   "$(python3 -c 'import json;print(json.load(open(".pm/tasks/feat-push.json"))["status"])')" "done"
eq "no current task" \
   "$(python3 -c 'import json;print(json.load(open(".pm/state.json"))["current"])')" "None"
if ls .pm/log/*.jsonl >/dev/null 2>&1; then ok "journal written"; else bad "journal written"; fi
has "journal records update" "$(cat .pm/log/*.jsonl)" '"kind": "update"'
eq "task records touched files" \
   "$(python3 -c 'import json;d=json.load(open(".pm/tasks/feat-push.json"));print("src/core/scheduler.py" in d["files"])')" \
   "True"
eq "no state paths leak into task files" \
   "$(python3 -c 'import json;d=json.load(open(".pm/tasks/feat-push.json"));print([f for f in d["files"] if f.startswith(("pm/", ".pm/"))])')" \
   "[]"
hasnt "no false sync warning right after finish" "$(pm show --brief)" "since last sync"
printf 'scratch\n' > scratch.txt && git add -A && git commit -qm "chore: manual commit"
has "manual commit shows up as drift" "$(pm show --brief)" "commits since last sync"
git rm -q scratch.txt && git commit -qm "chore: drop scratch"

# --------------------------------------------------------------------------
section "git-finish cleans the remote branch"
RG="$PARENT/gf-remote"; RO="$PARENT/gf-remote-origin.git"
rm -rf "$RG" "$RO" "${PARENT}/gf-remote-wt"
mkdir -p "$RG" && cd "$RG"
git init -q -b main . && git config user.email t@e.com && git config user.name t
git init -q --bare "$RO"
git remote add origin "$RO"
printf 'A = 1\n' > app.py
git add -A && git commit -qm "init"
git push -q -u origin main
pm init . >/dev/null 2>&1
git add -A && git commit -qm "chore: pm" && git push -q origin main
out=$(git-begin "remote cleanup" --branch feat/remote 2>&1)
RWT=$(printf '%s\n' "$out" | sed -n 's/^工作目录: //p')
cd "$RWT" && printf 'B = 2\n' >> app.py
git push -q -u origin feat/remote
out=$(git-finish "feat: remote cleanup" --merge --delete --push 2>&1); rc=$?
eq "finish with origin exit code" "$rc" "0"
has "finish pushes base" "$out" "已推送 main"
has "finish reports remote branch removal" "$out" "已删远端分支: origin/feat/remote"
if git -C "$RO" show-ref --verify -q refs/heads/feat/remote; then
  bad "remote branch deleted after finish"
else ok "remote branch deleted after finish"; fi
cd "$RG"

section "git-finish --prune-remote"
git push -q origin main:refs/heads/fix/leftover
out=$(git-finish --prune-remote 2>&1); rc=$?
eq "prune-remote exit code" "$rc" "0"
has "prune deletes merged remote branch" "$out" "已删: origin/fix/leftover"
if git -C "$RO" show-ref --verify -q refs/heads/fix/leftover; then
  bad "merged remote branch removed"
else ok "merged remote branch removed"; fi
printf 'C = 3\n' > extra.py && git add -A && git commit -qm "wip"
git push -q origin HEAD:refs/heads/feat/wip-keep
out=$(git-finish --prune-remote 2>&1)
has "prune keeps unmerged branch" "$out" "保留: feat/wip-keep"
if git -C "$RO" show-ref --verify -q refs/heads/feat/wip-keep; then
  ok "unmerged remote branch survives"
else bad "unmerged remote branch survives"; fi
out=$(git-finish --prune-remote --dry-run 2>&1)
has "dry-run prints a summary" "$out" "预演结果"
if git -C "$RO" show-ref --verify -q refs/heads/feat/wip-keep; then
  ok "dry-run deletes nothing"
else bad "dry-run deletes nothing"; fi
git reset -q --hard HEAD~1
cd "$WORK" || exit 1

# --------------------------------------------------------------------------
section "git-begin fetches latest before branching"
FG="$PARENT/fb-remote"; FO="$PARENT/fb-remote-origin.git"; FG2="$PARENT/fb-remote-other"
rm -rf "$FG" "$FO" "$FG2" "${PARENT}/fb-remote-wt"
mkdir -p "$FG" && cd "$FG"
git init -q -b main . && git config user.email t@e.com && git config user.name t
git init -q --bare -b main "$FO"
git remote add origin "$FO"
printf 'V = 1\n' > app.py
git add -A && git commit -qm "init"
git push -q -u origin main
git clone -q "$FO" "$FG2"
cd "$FG2" && git config user.email t@e.com && git config user.name t
printf 'V = 2\n' > app.py
git add -A && git commit -qm "upstream advance"
git push -q origin main:main
UPSTREAM_SHA=$(git rev-parse HEAD)
cd "$FG"
out=$(git-begin "fetch latest first" --branch feat/fetched 2>&1)
FWT=$(printf '%s\n' "$out" | sed -n 's/^工作目录: //p')
has "begin fetches remote" "$out" "已拉取远端最新引用: origin"
has "begin syncs base to upstream" "$out" "已同步基准: main → origin/main"
eq "local base fast-forwarded" "$(git rev-parse HEAD)" "$UPSTREAM_SHA"
eq "new worktree starts at upstream latest" "$(git -C "$FWT" rev-parse HEAD)" "$UPSTREAM_SHA"
has "new worktree has upstream file" "$(cat "$FWT/app.py" 2>/dev/null)" "V = 2"
cd "$FG2" && printf 'V = 3\n' > app.py && git add -A && git commit -qm "third" && git push -q origin main
cd "$FG"
out=$(git-begin "no fetch" --branch feat/nofetch --no-fetch 2>&1)
NFWT=$(printf '%s\n' "$out" | sed -n 's/^工作目录: //p')
has "--no-fetch skips fetch" "$out" "已跳过 git fetch"
eq "no-fetch worktree stays at stale ref" "$(git -C "$NFWT" rev-parse HEAD)" "$UPSTREAM_SHA"
cd "$WORK" || exit 1

# --------------------------------------------------------------------------
section "compress without a model degrades"
long=$(python3 -c 'print("x" * 2500)')
pm task open --title "long task" --desc "$long" --branch feat/long >/dev/null 2>&1
out=$(pm compress 2>&1)
has "compress reports skip" "$out" "压缩跳过"
eq "long description untouched" \
   "$(python3 -c 'import json,glob;print(len(json.load(open(glob.glob(".pm/tasks/feat-long.json")[0]))["desc"]))')" \
   "2500"
pm task close --branch feat/long >/dev/null 2>&1

section "tasks are keyed by branch (no numbering)"
pm task open --title "parallel branch" --branch feat/other >/dev/null 2>&1
if [ -f .pm/tasks/feat-other.json ]; then ok "task file named after branch"; else bad "task file named after branch"; fi
out=$(pm task open --title "duplicate" --branch feat/other 2>&1)
has "same branch reuses the open task" "$out" "已是进行中任务"
has "task list shows branches" "$(pm task list)" "feat/other"
hasnt "show --full has no task numbers" "$(pm show --full)" "T-0"
pm task close --branch feat/other >/dev/null 2>&1

# --------------------------------------------------------------------------
section "milestones drive progress"
pm milestone add "ship v0.1" --target 2026-12-31 >/dev/null
eq "progress is 0 with one open milestone" \
   "$(python3 -c 'import json;print(json.load(open(".pm/state.json"))["progress"]["percent"])')" "0"
hasnt "milestone carries no milestone number" "$(cat .pm/milestones.json)" 'M-0'
pm milestone done "ship v0.1" >/dev/null
eq "progress reaches 100" \
   "$(python3 -c 'import json;print(json.load(open(".pm/state.json"))["progress"]["percent"])')" "100"
has "milestone listed" "$(pm milestone list)" "ship v0.1"
hasnt "milestone list has no milestone numbers" "$(pm milestone list)" "M-0"

section "secrets never leave the machine"
cat > config_secret.py <<'PY'
API_KEY = "sk-abcdefghijklmnop1234567890"
DB_PASSWORD = "hunter2hunter2hunter2"
PY
git add config_secret.py && git commit -qm "chore: add fake secret for the redaction test"
out=$(pm update --since HEAD~1 --dry-run 2>&1)
has "dry run prints the prompt" "$out" "dry run"
has "redaction marker present" "$out" "***"
hasnt "api key is redacted" "$out" "sk-abcdefghijklmnop"
hasnt "password is redacted" "$out" "hunter2hunter2"
git rm -q config_secret.py && git commit -qm "chore: drop the fake secret"

section "codegraph index build"
if command -v codegraph >/dev/null 2>&1; then
  KG="$PARENT/kg-check"
  rm -rf "$KG" && mkdir -p "$KG/src" && cd "$KG"
  git init -q -b main . && git config user.email t@e.com && git config user.name t
  printf 'def add(a, b):\n    return a + b\n' > src/math.py
  git add -A && git commit -qm "init"
  env -u PM_SKIP_INDEX pm init . >/dev/null 2>&1
  if codegraph status --json . 2>/dev/null | grep -q '"initialized":true'; then
    ok "pm init builds the codegraph index"
  else
    bad "pm init builds the codegraph index"
  fi
  if [ -f .codegraph/.gitignore ]; then ok "index keeps its own gitignore"; else bad "index keeps its own gitignore"; fi
  # a repo with no indexable code must warn instead of claiming a usable index
  KG2="$PARENT/kg-empty"
  rm -rf "$KG2" && mkdir -p "$KG2" && cd "$KG2"
  git init -q -b main . && git config user.email t@e.com && git config user.name t
  printf '# notes\n' > notes.md && git add -A && git commit -qm "init"
  out=$(env -u PM_SKIP_INDEX pm init . 2>&1)
  has "empty index is reported, not hidden" "$out" "没有可识别的代码文件"
  cd "$WORK" || exit 1
else
  ok "codegraph not installed, index build skipped"
fi

section "doctor / repair"
out=$(pm doctor 2>&1); rc=$?
eq "doctor exit code" "$rc" "0"
has "doctor warns about origin" "$out" "未配置远端"
pm repair >/dev/null 2>&1 || bad "repair runs"
pm repair >/dev/null 2>&1
eq "repair keeps tree buildable" "$(pm tree | wc -l | awk '{print ($1>0)?"1":"0"}')" "1"
has "journal uses union merge" "$(cat .gitattributes 2>/dev/null)" ".pm/log/*.jsonl merge=union"

section "rollback"
printf '\n"junk": true\n}\n' >> .pm/project.json
out=$(pm rollback 2>&1)
has "rollback reports restore" "$out" "已把 .pm 恢复成 HEAD"
hasnt "rollback removed junk" "$(cat .pm/project.json)" "junk"
out=$(pm rollback 2>&1); rc=$?
eq "rollback is idempotent" "$rc" "0"
has "rollback lists untracked files instead of deleting" "$out" "未跟踪"

# --------------------------------------------------------------------------
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
