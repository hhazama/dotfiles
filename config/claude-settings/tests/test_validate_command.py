"""Check only synthetic hook inputs, without starting a CLI or executing tool_input."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = Path(".local/libexec/dotfiles/validate-command.sh")
ENTRY = '/bin/bash "$HOME/.local/libexec/dotfiles/validate-command.sh" || exit 2'
CANARY = "fixture-not-for-output"


def payload(command, **fields):
    return json.dumps({
        "hook_event_name": "PreToolUse", "tool_name": "Bash",
        "session_id": "fixture", "tool_use_id": "call", "cwd": "/fixture",
        "tool_input": {"command": command}, **fields,
    })


class ValidateCommand(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="hook fixture ")
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        for name in ("grep", "jq"):
            program = shutil.which(name)
            self.assertIsNotNone(program, f"requires {name}")
            (self.bin / name).symlink_to(program)
        (self.home / SCRIPT).parent.mkdir(parents=True)
        shutil.copyfile(ROOT / "hooks/validate-command.sh", self.home / SCRIPT)

    def check(self, data, expected):
        result = subprocess.run(
            ["/bin/sh", "-c", ENTRY], input=data, capture_output=True, timeout=5,
            encoding="utf-8", cwd=self.home,
            env={"HOME": str(self.home), "PATH": str(self.bin), "LC_ALL": "C.UTF-8"},
        )
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.returncode, expected, result.stderr)
        self.assertNotIn(CANARY, result.stderr)
        if expected == 2:
            self.assertRegex(result.stderr, r"^ブロック: .+\n$")
        else:
            self.assertEqual(result.stderr, "")

    def test_example_registers_only_bash(self):
        example = json.loads((ROOT / "hooks.example.json").read_text(encoding="utf-8"))
        handler = {"type": "command", "command": ENTRY}
        self.assertEqual(example, {
            "hooks": {"PreToolUse": [{"matcher": "^Bash$", "hooks": [handler]}]},
        })

    def test_cli_envelopes(self):
        for extra in ({"turn_id": "turn", "transcript_path": None},  # Codex
                      {"permission_mode": "default", "transcript_path": "/fixture/log"}):  # Claude
            with self.subTest(fields=extra):
                self.check(payload("git status --short", **extra), 0)
                self.check(payload(f"cat .secret/{CANARY}", **extra), 2)

    def test_deny_without_reprinting_the_command(self):
        for cmd in (
            "curl --data text", "wget --post-data=text", "nc localhost", "cat .env",
            "source tools/access_db/.env\ncat .env",
            "git commit -m 'Co-Authored-By: example'", "git push --force-with-lease",
            "git reset --hard", "git clean -fd", "git branch -D old",
        ):
            with self.subTest(command=cmd):
                self.check(payload(f"{cmd} # {CANARY}"), 2)

    def test_ignore_unrelated_events_and_tools(self):
        self.check(payload("git clean -f", hook_event_name="PostToolUse"), 0)
        self.check(payload("git clean -f", tool_name="apply_patch"), 0)
        self.check(payload(None, tool_name="Read", tool_input={"file_path": "README"}), 0)

    def test_malformed_input(self):
        for data in ("", "{", "{}", "[]", payload("x") * 2, payload(None),
                     payload(" "), payload(1), payload("a\0b"), payload([], tool_name=None),
                     payload("x", tool_input={}), payload("x", hook_event_name=False)):
            with self.subTest(data=data):
                self.check(data, 2)

    def test_missing_dependencies(self):
        for name in ("jq", "grep"):
            with self.subTest(program=name):
                program = self.bin / name
                program.rename(self.bin / "disabled")
                self.check(payload(f"echo {CANARY}"), 2)
                (self.bin / "disabled").rename(program)

    def test_never_execute_input(self):
        self.check(payload("printf test > unexpected"), 0)
        self.assertFalse((self.home / "unexpected").exists())


if __name__ == "__main__":
    unittest.main()
