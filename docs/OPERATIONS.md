# 実機の構成とセットアップ

開発作業だけなら [README の検証手順](../README.md) を使う。以下の適用コマンドは人が対象環境を確認して実行するもので、並列作業用の worktree からは実行しない。
Ansible は設定ファイルへのリンク作成やツールのインストールを行う。適用前に既存設定をバックアップする。

## 初回インストール

[install.sh](../install.sh) を確認し、対象マシンで実行する。リモートから取得する場合も、実行前に中身を確認する。

```bash
installer=$(mktemp) && curl -fsSL https://raw.githubusercontent.com/hhazama/dotfiles/main/install.sh -o "$installer" && less "$installer"
```

取得に成功し、内容を確認したら同じシェルで `bash "$installer"` を実行する。
この処理は SSH 鍵（`~/.ssh/id_ed25519_hhazama`）がなければ作成し、公開鍵をローカルの `authorized_keys` に追加する。必要に応じて **公開鍵（.pub）のみ** を GitHub に登録する。
さらに `DATA_DIR` の権限を変更し、リポジトリを clone または更新してセットアップを実行する。確認したスクリプト以外にも、この時点で取得したコードが実行される。

## クローン済みの環境

`bash scripts/setup.sh --preflight` は sudo・apt・Playbook 適用なしで、Ansible の両 CLI、`/usr/bin/python3` と Playbook 資材を確認する。前提が不足すると非ゼロで終了する。

適用はリポジトリのルートで、目的に合う方だけを実行する。

- 全ロールを適用: `bash scripts/setup.sh`
- 特定のタグのみ適用: `bash scripts/setup.sh --tags zsh`（`zsh` は例）

## アーキテクチャ

### ディレクトリ構成

- **ansible/**: Ansible playbook とロール
  - **site.yml**: メインの playbook
  - **roles/**: 各種設定を管理するロール
    - `apt`: apt パッケージのインストール
    - `homebrew`: Homebrew のインストール
    - `links`: config ディレクトリ内のファイルを `~/.config/` にシンボリックリンク
    - `docker`: Docker のセットアップ
    - `zsh`: zsh の設定
    - `mise`: mise(ランタイムバージョン管理ツール)のセットアップと、mise で入れた言語でビルドするツール(herdr-status など)のインストール
    - `ssh`: SSH 設定
    - その他: `win32yank`, `sudoers`

- **config/**: 各種ツールの設定ファイル
  - Ansible の `links` ロールにより `~/.config/` 配下にシンボリックリンクが作成される
  - 主要な設定: `nvim`, `tmux`, `zsh`, `git`, `starship`, `navi`, `lazygit`, `lazydocker` など

- **home/**: ホームディレクトリ直下のミラー管理（例: `home/.gemini/`）
  - Ansible の `links` ロールにより `~/.gemini/` 等の実配置パスへファイル／サブディレクトリ単位でリンク（ランタイムが書き換える `settings.json` のみ初回コピー）される

- **scripts/**: セットアップスクリプト
  - `setup.sh`: Ansible のインストールと実行

- **config/zsh/**: zsh 設定一式。`~/.zshenv`(→ `config/zsh/.zshenv`)が `ZDOTDIR` を `~/.config/zsh` に設定し、`$ZDOTDIR/.zshrc` を読み込む

### 設定ファイルの管理方法

1. `config/` ディレクトリ配下に各ツールの設定を配置
2. Ansible の `links` ロールが `config/` 配下の第1階層のディレクトリ（[除外設定](../ansible/vars/default.yml)を除く）を `~/.config/` にシンボリックリンク
3. zsh の入口は `~/.zshenv`(→ `config/zsh/.zshenv`)。これが `ZDOTDIR=~/.config/zsh` を設定し `$ZDOTDIR/.zshrc` 以下を読み込む

### 環境変数とパス

- **XDG_CONFIG_HOME**: `~/.config`
- **ZDOTDIR**: zsh 設定ディレクトリ
- **DATA_DIR**: `/data` (リポジトリのクローン先のベースディレクトリ)

## 設定ファイルの変更方法

### config 配下の設定を変更する場合

1. [開発規約](../AGENTS.md)に従い、作業用の checkout で `config/<ツール名>/` を変更・検証
2. 承認後、実機が参照している checkout に反映する。リンク先の変更はすぐに見えるため、移動・削除前に参照元を確認する
3. 必要に応じて設定を再読み込み（例: `source ~/.config/zsh/.zshrc`）。リンクを再作成する場合は `bash scripts/setup.sh --tags links` を使う

### herdr-status を変更する場合

`config/herdr/herdr-status/`(Rust)は herdr のタブ行・サイドバー・`prefix+t` のポップアップに出す情報を集めるバイナリで、symlink ではなく `~/.local/bin/herdr-status` にインストールして使う(mise ロールのタグ `herdr-status`)。変更したら、リポジトリ直下から次を実行して再インストールする。

```bash
(cd config/herdr/herdr-status && cargo test --locked) &&
  bash scripts/setup.sh --tags herdr-status
```

### Ansible ロールを変更する場合

1. `ansible/roles/<ロール名>/tasks/main.yml` を編集
2. まず検証用の環境で内容を確認してから、承認された範囲で全ロールまたは特定タグを適用する
3. 動作と適用した範囲を記録する

## よく使うコマンド

```bash
# zsh 設定の再読み込み
so  # alias for 'source ${ZDOTDIR}/.zshrc'

# dotfiles ディレクトリへ移動
dot  # alias for 'cd /data/repos/hhazama/dotfiles'

# Ansible の特定ロールのみ実行
(cd ansible && ansible-playbook -i ./hosts/local \
  --extra-vars "ansible_exec_user=$USER" --extra-vars "ansible_exec_user_home=$HOME" ./site.yml --tags zsh)
```

## 任意の開発用コマンド

- `make setup-hooks`: pre-commit、commit-msg、pre-push フックを導入する。Git のフックは worktree 間で共通なので、作業者と合意してから実行する。
- `make lint`: shellcheck / shfmt / yamllint / ansible-lint（助言用）。
- `make secrets`: gitleaks で秘密情報を走査する。
- `make check`: Ansible の `--check --diff` で links のドリフトを調べる。実機の情報を参照するため、出力をそのまま公開しない。

## 環境依存の設定

- 環境固有の設定は `config/zsh/conf.d/local.zsh` に記載する(gitignore 対象)
- サンプルとして `config/zsh/conf.d/local.zsh.sample` が存在する
