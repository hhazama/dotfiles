#!/usr/bin/env bash
# 一時的な Git リポジトリだけで確認。実際のエージェント・セッションには依存しない。
set -euo pipefail

cmd="$(cd "$(dirname "$0")/../bin" && pwd)/agent-handoff"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_COUNT=0
export GIT_CEILING_DIRECTORIES="$tmp" GIT_ALLOW_PROTOCOL=''
export GIT_AUTHOR_NAME=test GIT_COMMITTER_NAME=test
export GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_EMAIL=test@example.invalid

# JSON 全体を比較し、パスなどの余分なフィールドがないこともチェック。
check() {
  local label=$1 json
  json=$("$cmd")
  [[ -n "$json" && "$json" != *$'\n'* ]]
  jq -e --arg branch "$2" --arg head "$3" --argjson counts "$4" '
    . == {branch: (if $branch == "" then null else $branch end),
          head: (if $head == "" then null else $head end),
          staged: $counts[0], unstaged: $counts[1], untracked: $counts[2], conflicted: $counts[3]}
  ' <<<"$json" >/dev/null || { echo "FAIL - $label: $json" >&2; exit 1; }
  echo "ok - $label"
}

mkdir "$tmp/outside"
cd "$tmp/outside"
if "$cmd" >"$tmp/out" 2>"$tmp/err" || [[ -s "$tmp/out" || ! -s "$tmp/err" ]]; then
  echo 'FAIL - リポジトリ外で変更なしとして扱わない' >&2
  exit 1
fi
echo 'ok - リポジトリ外では JSON を出さず異常終了'

git init -q -b main "$tmp/test repo"
cd "$tmp/test repo"
check '初回コミット前' main '' '[0,0,0,0]'
echo base > tracked
echo other > original
git add tracked original
git commit -qm base
base=$(git rev-parse HEAD)
check '変更なし' main "$base" '[0,0,0,0]'

# 同一ファイルの二段階の変更・リネーム・サブディレクトリ内の特殊な名前。
echo staged > tracked
git add tracked
echo unstaged > tracked
git mv original 'new name'
# 内容を変えずに時刻だけずらし、通常の status ならインデックスを更新する状態にする。
touch -d '2000-01-01' 'new name'
mkdir sub
touch sub/a sub/$'line\n? name'
before=$(stat -c '%i %y' .git/index)
(cd sub && check 'ステージ済み / 未ステージ / 未追跡' main "$base" '[2,1,2,0]')
[[ "$before" = "$(stat -c '%i %y' .git/index)" ]]
echo 'ok - インデックスを更新しない'

git worktree add -q --detach "$tmp/other tree" "$base"
cd "$tmp/other tree"
check '別 worktree の detached HEAD' '' "$base" '[0,0,0,0]'
git switch -qc feature/one
echo one > tracked
git commit -qam one
git switch -qc feature/two "$base"
echo two > tracked
git commit -qam two
if git merge --no-edit feature/one >/dev/null; then
  echo 'FAIL - 競合するテストデータを作成できない' >&2
  exit 1
fi
check '競合は別集計' feature/two "$(git rev-parse HEAD)" '[0,0,0,1]'
