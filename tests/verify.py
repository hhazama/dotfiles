"""PR と手元の共通検証。設定の読み込み・インストール・Ansible の実行はしない。"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

if sys.version_info < (3, 11):
    sys.exit("make verify: Python 3.11+ が必要です (tomllib)")

import tomllib

TESTS = (
    ("bash", "ansible/tests/setup.sh"),
    ("zsh", "-df", "config/zsh/tests/agent-worktree.zsh"),
    ("python3", "-IB", "config/claude-settings/tests/test_validate_command.py"),
    ("bash", "config/scripts/test/agent-handoff.test.sh"),
    ("bash", "config/scripts/test/claude-agents-lib.test.sh"),
    ("bash", "scripts/test-antigravity-hooks.sh"),
)
SHEBANG = re.compile(rb"^#!\s*(?:\S*/)?(?:env\s+)?(bash|sh|zsh|python3)\b")


def tracked_files(env):
    # 作業ツリーの内容を検査。サブモジュールやリンク先は走査しない。
    entries = subprocess.check_output(["git", "ls-files", "--stage", "-z"], env=env)
    for entry in entries.split(b"\0"):
        if entry.startswith(b"100"):
            metadata, name = entry.split(b"\t", 1)
            yield Path(os.fsdecode(name)), metadata.startswith(b"100755")


def file_type(path, executable):
    if path.name in {".zprofile", ".zshrc", ".zshenv", ".zlogin", ".zlogout"}:
        return "zsh"
    if path.name.endswith((".zsh", ".zsh.sample")):
        return "zsh"
    if path.suffix in {".json", ".toml", ".py"}:
        return path.suffix[1:]
    if path.name == "Cargo.lock":
        return "toml"
    if executable or path.suffix in {".sh", ".bash", ""}:
        with path.open("rb") as stream:
            match = SHEBANG.match(stream.readline(256))
        if match:
            lang = match[1].decode()
            return "py" if lang == "python3" else lang
        if path.suffix in {".sh", ".bash"}:
            return "bash"


def reject_constant(value):
    raise ValueError(f"invalid JSON constant: {value}")


def check_syntax(env):
    counts = Counter()
    failed = False
    for path, executable in tracked_files(env):
        try:
            if path.resolve() != path.absolute() or not path.is_file():
                raise ValueError("通常ファイルではありません")
            kind = file_type(path, executable)
            if not kind:
                continue
            if kind == "py":
                compile(path.read_bytes(), str(path), "exec")
            elif kind == "toml":
                tomllib.loads(path.read_text(encoding="utf-8"))
            elif kind == "json":
                json.loads(path.read_bytes(), parse_constant=reject_constant)
            else:
                flag = "-fn" if kind == "zsh" else "-n"
                subprocess.run([kind, flag, "--", path], env=env, check=True)
            counts[kind] += 1
        except (OSError, ValueError, SyntaxError, subprocess.CalledProcessError) as exc:
            print(f"{path}: {exc}", file=sys.stderr)
            failed = True
    if failed or not counts:
        sys.exit("構文検査に失敗しました")
    print("syntax:", dict(sorted(counts.items())), flush=True)


def main():
    for command in ("git", "bash", "zsh", "jq", "flock", "ps"):
        if not shutil.which(command):
            sys.exit(f"make verify: {command} が必要です")
    # 実 HOME の設定、BASH_ENV、Git のフック・署名・作業ツリー指定等を引き継がない。
    with tempfile.TemporaryDirectory(prefix="dotfiles-verify-", dir="/tmp") as tmp:
        env = {
            "PATH": os.environ["PATH"],
            "HOME": tmp,
            "TMPDIR": tmp,
            "GIT_CONFIG_NOSYSTEM": "1",
            "LC_ALL": "C.UTF-8",
        }
        check_syntax(env)
        for command in TESTS:
            print("test:", *command, flush=True)
            if subprocess.run(command, env=env).returncode:
                sys.exit(f"失敗: {command[-1]}")


if __name__ == "__main__":
    main()
