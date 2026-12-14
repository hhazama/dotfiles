# Codex CLI / Claude Code 共通の Bash チェック（任意）

[設定例](hooks.example.json) は、両 CLI の `PreToolUse` で **Bash だけ**を対象に
[validate-command.sh](hooks/validate-command.sh) を呼ぶ。自動登録しない。
Linux / WSL 内の CLI と `/bin/bash`、`jq`、GNU grep が前提。Windows ネイティブは対象外。

## 導入前の確認

リポジトリ直下で実行する。Python 3 の標準ライブラリを使い、一時 HOME に置いたスクリプトに
架空のイベントを渡す。CLI の起動、実セッションの読み込み、入力コマンドの実行は不要。

```sh
python3 -B config/claude-settings/tests/test_validate_command.py
```

1. スクリプトと設定例をレビューし、使う場合だけスクリプトを自分だけが変更できる
   `~/.local/libexec/dotfiles/validate-command.sh` にコピーする。既存ファイルは上書きしない。
   リポジトリの更新で実行内容が変わらないよう、リンクではなくコピーを使う。
2. 設定例の `hooks.PreToolUse` 配列の要素を、使う CLI の設定に手で追加する。
   既存のフック・権限設定は残し、同じ処理を重複登録しない。
   - **Codex CLI**: `$CODEX_HOME/hooks.json`（未指定なら `~/.codex/hooks.json`）。
     すでに `config.toml` にフックがある場合は、そちらの形式に合わせて一方だけに登録する。
     未確認のフックはスキップされるので、対話時に `/hooks` で定義と実行先を確認し、信頼できる場合だけ承認する。
   - **Claude Code**: プロジェクト限定なら `.claude/settings.local.json`、全体なら通常
     `~/.claude/settings.json`。対話時に `/hooks` で設定元を確認する。
     非対話実行ではワークスペースの信頼確認が表示されないため、事前にプロジェクトの設定も確認する。
3. 更新時もコピー前に差分を確認する。解除する場合は、追加した要素を両 CLI から外してからコピーを削除する。

## 保護範囲

- `tool_input.command` を文字列として調べ、機密ファイルの参照や破壊的 Git 操作などの
  既知パターンに一致した場合や、対象入力を検証できない場合は、固定の理由を標準エラーに出して
  終了コード 2 で拒否する。正常時の無出力・終了コード 0 は **許可の付与ではない**。
- 正規表現には誤検知・見逃しがある。ファイル編集ツール、MCP、スクリプト内部などは検査しない。
  未登録・未信頼・タイムアウトなどでフックが動かなければ、このチェックは効かない。
- **サンドボックスの代替ではない。** Codex のサンドボックスと権限昇格の承認、
  Claude Code の権限ルールと Bash サンドボックスは別に管理する。Claude Code のコマンドフック自体は
  Bash サンドボックスの外で動く。実行ファイルと依存コマンドの配置先も信頼できることを確認する。

公式仕様：[Codex Hooks](https://learn.chatgpt.com/docs/hooks) /
[Codex の権限とサンドボックス](https://learn.chatgpt.com/docs/agent-approvals-security) /
[Claude Code Hooks](https://code.claude.com/docs/en/hooks) /
[Claude Code のサンドボックス](https://code.claude.com/docs/en/sandboxing)
