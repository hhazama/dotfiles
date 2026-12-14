#!/usr/bin/env zsh
# 実行: zsh -df config/zsh/tests/agent-worktree.zsh
set -eu

tmp=$(mktemp -d "${TMPDIR:-/tmp}/agent-worktree.XXXXXXXX")
readonly tmp=${tmp:A}
trap 'cd /; rm -rf -- "$tmp"' EXIT
export HOME="$tmp" TMUX=''

# Git は一時リポジトリだけで実行し、利用者の設定・hooks は引き継がない。
git() {
	env -i PATH="$PATH" HOME="$HOME" GIT_CONFIG_NOSYSTEM=1 git \
		-c core.hooksPath=/dev/null -c user.name=Test -c user.email=test@example.invalid "$@"
}
typeset -a calls
zle() { :; }
claude() { calls+=(claude "$@"); }
codex() { calls+=(codex "$@"); }
tmux() { calls+=(tmux "$@"); }
source "${0:A:h}/../conf.d/functions/claude.zsh"

repo="$HOME/agent repo"
dir="$repo-wt/feature-x"
git init -q -b main "$repo"
cd "$repo"
git commit -q --allow-empty -m base
base=$(git rev-parse HEAD)
git commit -q --allow-empty -m next

# 新規作成時だけベースを使い、再開時はブランチや作業中のファイルを変えない。
codex-worktree feature/x "$base"
[[ $PWD == "$dir" && "$calls" == codex && $(git rev-parse HEAD) == "$base" ]]
print -r -- draft > draft.txt
cd "$repo"
calls=()
claude-worktree feature/x
[[ $PWD == "$dir" && "$calls" == claude && $(<draft.txt) == draft && $(git rev-parse HEAD) == "$base" ]]
cd "$repo"

# 名前の衝突、別リポジトリ、サブディレクトリ、detached HEAD では起動しない。
calls=()
expect_refusal() {
	if "$@" 2>"$HOME/error"; then
		print -u2 -r -- "unexpected launch: $*"
		exit 1
	fi
	[[ $PWD == "$repo" && ${#calls} == 0 && -s "$HOME/error" ]]
}
expect_refusal claude-worktree feature-x
git init -q -b foreign "$repo-wt/foreign"
expect_refusal codex-worktree foreign
git worktree add -q -b nested "$HOME/other"
mkdir "$HOME/other/subdir"
ln -s "$HOME/other/subdir" "$repo-wt/nested"
expect_refusal claude-worktree nested
git -C "$dir" switch -q --detach
expect_refusal codex-worktree feature/x

# tmux では作業ディレクトリとコマンドだけを渡し、親シェルは移動しない。
TMUX=stub
git branch task
codex-worktree task
[[ $PWD == "$repo" && ${#calls} == 7 && "$calls[4]" == "$repo-wt/task" ]]
[[ "$calls" == "tmux new-window -c $repo-wt/task -n task codex" ]]
calls=()
claude-worktree task
[[ $PWD == "$repo" && ${#calls} == 7 && "$calls" == "tmux new-window -c $repo-wt/task -n task claude" ]]
print -r -- 'agent-worktree: ok'
