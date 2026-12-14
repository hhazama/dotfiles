### Claude Code ###
# 過去セッションを resume (claude -r)。worktree-cd と同じく行を差し替えて実行する
widget::claude::resume() {
	BUFFER="claude -r"
	zle accept-line
}
zle -N widget::claude::resume

# 起動中セッション一覧ポップアップ。tmux ペインへジャンプする作りのため tmux 内限定
widget::claude::sessions() {
	if [[ -z "$TMUX" ]]; then
		zle -M "claude-sessions は tmux 内でのみ使用できます"
		return 1
	fi
	tmux display-popup -w 90% -h 90% -E claude-sessions
	zle reset-prompt
}
zle -N widget::claude::sessions

# 並列セッション用。ベースは新規ブランチ作成時のみ使用する。
#   worktree は <repo親>/<repo名>-wt/<ブランチ名の / を - に置換> に作られる
#   後片付け: git worktree remove <dir> && git branch -d <ブランチ名>
claude-worktree() { _agent_worktree claude "$@"; }
codex-worktree()  { _agent_worktree codex "$@"; }

_agent_worktree() {
	local agent="$1"
	shift
	if [[ -z "$1" ]]; then
		echo "使い方: ${agent}-worktree <ブランチ名> [ベースブランチ]" >&2
		return 1
	fi
	local repo_root
	repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || {
		echo "gitリポジトリ内で実行してください" >&2
		return 1
	}
	local branch="$1"
	local base="${2:-HEAD}"
	local dir="${repo_root:h}/${repo_root:t}-wt/${branch//\//-}"

	if [[ ! -d "$dir" ]]; then
		mkdir -p "${dir:h}" || return 1
		if git show-ref --verify --quiet "refs/heads/${branch}"; then
			git worktree add "$dir" "$branch" || return 1
		else
			git worktree add -b "$branch" "$dir" "$base" || return 1
		fi
	fi

	# feature/x と feature-x は同じパスになる。別リポジトリや親の誤認も防ぐ。
	local common target_common target_root target_ref
	common=$(git rev-parse --path-format=absolute --git-common-dir) || return 1
	if ! target_common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) ||
		[[ ! "$common" -ef "$target_common" ]] ||
		! target_root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) ||
		[[ ! "$dir" -ef "$target_root" ]] ||
		! target_ref=$(git -C "$dir" symbolic-ref -q HEAD 2>/dev/null) ||
		[[ "$target_ref" != "refs/heads/$branch" ]]; then
		print -u2 -r -- "$dir は $branch の worktree ではないため、$agent を起動しません"
		return 1
	fi

	if [[ -n "$TMUX" ]]; then
		tmux new-window -c "$dir" -n "${branch//\//-}" "$agent"
	else
		cd "$dir" && "$agent"
	fi
}
