#!/usr/bin/env bash
# PATH をスタブに限定し、sudo / apt / Ansible の実物には触れない。
set -euo pipefail
unset CDPATH
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
trap 'echo "FAIL: setup.sh test line $LINENO" >&2' ERR

repo="$tmp/dot files"
bin="$tmp/bin"
mkdir -p "$bin" "$tmp/home" "$repo/scripts" "$repo/ansible"/{hosts,vars}
cp "$root/scripts/setup.sh" "$repo/scripts/"
cp "$root/ansible"/{ansible.cfg,site.yml} "$repo/ansible/"
cp "$root/ansible/hosts/local" "$repo/ansible/hosts/"
cp "$root/ansible/vars/default.yml" "$repo/ansible/vars/"
ln -s "$(command -v dirname)" "$bin/dirname"
cat >"$bin/stub" <<'STUB'
#!/bin/bash
tool=${0##*/}
if [[ $tool == whoami ]]; then
	echo tester
	exit 0
fi
printf '%s\n' "$tool" "$@" >>"$LOG"
[[ $tool != "$BROKEN" && $tool != sudo ]]
STUB
chmod +x "$bin/stub"
ln -s stub "$bin/whoami"
ln -s stub "$bin/sudo"

expect_status() {
	local expected=$1 status=0
	shift
	: >"$tmp/log"
	env -i PATH="$bin" HOME="$tmp/home" TMPDIR="$tmp" LOG="$tmp/log" BROKEN="${broken:-}" \
		/bin/bash "$repo/scripts/setup.sh" "$@" >"$tmp/output" 2>&1 || status=$?
	if (( status != expected )); then
		echo "FAIL: $* (expected=$expected, got=$status)" >&2
		cat "$tmp/output" "$tmp/log" >&2
		exit 1
	fi
}

expect_status 1 --preflight
[[ ! -s $tmp/log ]]
ln -s stub "$bin/ansible"
expect_status 1 --preflight
grep -q ansible-playbook "$tmp/output"
ln -s stub "$bin/ansible-playbook"
broken=ansible expect_status 1 --preflight
broken=ansible-playbook expect_status 1 --preflight
expect_status 0 --preflight
printf '%s\n' ansible --version ansible-playbook --version >"$tmp/versions"
diff -u "$tmp/versions" "$tmp/log"

expect_status 2 --preflight --tags links
[[ ! -s $tmp/log ]]
expect_status 2 --tags links --preflight
[[ ! -s $tmp/log ]]
expect_status 0 --tags links --extra-vars 'message=two words' --limit '*'
{
	cat "$tmp/versions"
	printf '%s\n' ansible-playbook -i ./hosts/local --extra-vars ansible_exec_user=tester \
		--extra-vars "ansible_exec_user_home=$tmp/home" ./site.yml --tags links \
		--extra-vars 'message=two words' --limit '*'
} | diff -u - "$tmp/log"

mv "$repo/ansible/site.yml" "$repo/ansible/site.yml.disabled"
expect_status 1 --preflight
[[ ! -s $tmp/log ]]
echo "PASS: setup.sh"
