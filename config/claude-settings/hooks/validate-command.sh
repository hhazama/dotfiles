#!/bin/bash
# Codex / Claude Code の PreToolUse (Bash) 専用。入力のコマンドは実行も出力もしない。
# 拒否は両 CLI 共通の exit 2。正常時は明示的に承認せず、各 CLI の権限判定に戻す。
deny() {
	printf 'ブロック: %s\n' "$1" >&2
	exit 2
}

command -v jq >/dev/null || deny "入力の検証には jq が必要です"

# JSON は 1 件のみ。対象外は空文字、不正な入力は失敗にして区別する。
# Bash の変数には NUL を保持できないため、取り出す前に拒否する。
COMMAND=$(jq -ers '
	def valid_string: type == "string" and test("\\S") and (index("\u0000") == null);
	if length != 1 then error("input") else .[0] end
	| if (.hook_event_name | valid_string | not) then error("event")
	  elif .hook_event_name != "PreToolUse" then ""
	  elif (.tool_name | valid_string | not) then error("tool")
	  elif .tool_name != "Bash" then ""
	  elif (.tool_input.command | valid_string) then .tool_input.command
	  else error("command") end
' 2>/dev/null) || deny "フックの入力を検証できませんでした"
[[ -n $COMMAND ]] || exit 0

# grep の不一致 (1) と検証失敗 (2 以上) を区別する。
matches() {
	local status=0
	printf '%s\n' "$COMMAND" | grep -E "$@" >/dev/null 2>&1 || status=$?
	((status <= 1)) || deny "コマンドを検証できませんでした。GNU grep を確認してください"
	return "$status"
}

# 機密ファイルパターン
if matches '\.ssh/|\.aws/|\.azure/|\.gnupg/|\.docker/|credentials|id_rsa|id_ed25519|\.secret'; then
	deny "機密ファイルへのアクセスが検出されました"
fi

# 外部通信による情報流出の検知
if matches '\bcurl\b.*\s--data\b|\bcurl\b.*\s-d\b|\bcurl\b.*\s-X\s*POST\b|\bcurl\b.*--upload-file'; then
	deny "curl によるデータ送信は禁止されています"
fi
if matches '\bwget\b.*--post'; then
	deny "wget によるPOSTリクエストは禁止されています"
fi
if matches '\bnc\b|\bncat\b|\bnetcat\b'; then
	deny "nc/ncat/netcat による通信は禁止されています"
fi

# .env ファイルの読み取り検知。既存の例外は単独のコマンドに限る。
if matches '(cat|head|tail|less|more|bat)\s+.*\.env(\s|$|\.)|source\s+.*\.env' &&
	[[ $COMMAND != 'source tools/access_db/.env' ]]; then
	deny ".envファイルの内容読み取りは禁止されています"
fi

# コミットメッセージへの Co-Authored-By 付与を検知
if matches '\bgit\s+commit\b' && matches -i 'co-authored-by'; then
	deny "コミットメッセージに Co-Authored-By は付けないルールです。トレーラーを除いて commit してください"
fi

# Git force操作の検知
# 行頭に限らず && ; | $( の後ろも見る。先頭の環境変数代入と git -C <dir> / -c k=v などのグローバルオプションも挟める
GIT_PREFIX='(^|[;&|({`]|\$\()\s*(\S+=\S*\s+)*git(\s+-[cC]\s+\S+|\s+--\S+)*\s+'
# -uf のようなまとめ書き、--force-with-lease=<ref>:<sha>、refspec 先頭の + も force になる
if matches "${GIT_PREFIX}"'push\b.*(\s-[a-zA-Z]*f[a-zA-Z]*\b|\s--force(-with-lease|-if-includes)?\b|\s--mirror\b|\s\+\S)'; then
	deny "git push --force は禁止されています"
fi
if matches "${GIT_PREFIX}"'reset\b.*\s--hard\b'; then
	deny "git reset --hard は禁止されています"
fi
if matches "${GIT_PREFIX}"'clean\b.*\s-[a-zA-Z]*f'; then
	deny "git clean -f は禁止されています"
fi
if matches "${GIT_PREFIX}"'branch\b.*\s-D\b'; then
	deny "git branch -D は禁止されています"
fi

exit 0
