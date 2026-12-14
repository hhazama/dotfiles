# dotfiles

Ansible で WSL / Linux の設定を管理する。初回導入や既存環境への反映は [実機のセットアップ](docs/OPERATIONS.md)、ツール一覧は [docs/TOOLS.md](docs/TOOLS.md) を参照。

## Codex / Claude Code での開発

[共通の開発規約](AGENTS.md)はリポジトリのルートに置く。[Codex](https://learn.chatgpt.com/docs/agent-configuration/agents-md) 向けの `AGENTS.md` を [Claude Code](https://code.claude.com/docs/en/memory) でも使えるよう、[CLAUDE.md](CLAUDE.md) から `@AGENTS.md` で取り込む。ユーザー全体の設定は変更しない。
任意のコマンド検査フックは [設定例と制約](config/claude-settings/README.md) を確認してから導入する。

### 1. Issue ごとに作業場所を分ける

[Issue](.github/ISSUE_TEMPLATE/change.md) の完了条件と担当パスを決める。実機からリンクされた checkout は編集しない。
次はリポジトリ直下で、合意したローカルの `main` から新しい [worktree](https://git-scm.com/docs/git-worktree) を作る例。番号と名前は置き換える。

```bash
base=$(git rev-parse --verify 'refs/heads/main^{commit}') &&
  git worktree add -b issue-123/zsh-startup ../dotfiles-wt/issue-123-zsh-startup "$base" &&
  cd ../dotfiles-wt/issue-123-zsh-startup &&
  git status --short --branch && git rev-parse HEAD
```

または、[関数](config/zsh/conf.d/functions/claude.zsh)を読み込んだ zsh なら下記の**どちらか一方**で worktree の作成と CLI の起動をまとめられる。

```zsh
base=$(git rev-parse --verify 'refs/heads/main^{commit}') && codex-worktree issue-123/zsh-startup "$base"
```

```zsh
base=$(git rev-parse --verify 'refs/heads/main^{commit}') && claude-worktree issue-123/zsh-startup "$base"
```

既存のローカルブランチがある場合、zsh 関数は指定した基準より既存ブランチを優先する。再開時は未コミットの変更や履歴を確認する。
並列作業では同じ基準 SHA を共有し、担当ごとに別のブランチ・ディレクトリを使う。

### 2. 検証し、結果を引き継ぐ

Linux / WSL でクローンしたリポジトリを使う。必要なツールは Git、Make、Bash、Zsh、Python 3.11 以上、jq、GNU coreutils・grep・sed・diff、flock（util-linux）、ps（procps）。セットアップのテストでは `/usr/bin/python3` の存在も確認する。

```bash
make verify  # 追跡中のスクリプト・JSON・TOML の構文検査と一時 HOME でのテスト。Ansible の適用なし
```

新規ファイルは内容を確認して対象だけをステージしてから検証する。PR の CI も `make verify` を使う。

`agent-handoff`（未導入ならルートで `bash config/scripts/bin/agent-handoff`）でブランチ、HEAD、変更や競合の件数を確認できる。ブランチ名や SHA を共有してよいか確認し、[引き継ぎ欄](.github/pull_request_template.md)には実測と未検証を分けて記入する。テストの成功は実機への適用や公開の許可を意味しない。
