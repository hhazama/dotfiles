#!/usr/bin/env bash
set -eu

# --preflight は単独で使う。引数の順序にかかわらず誤って導入・適用しない。
preflight=false
for arg in "$@"; do
	if [[ $arg == --preflight ]]; then
		if (( $# != 1 )); then
			echo "Usage: bash scripts/setup.sh --preflight" >&2
			exit 2
		fi
		preflight=true
	fi
done

unset CDPATH
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../ansible"
for file in ansible.cfg hosts/local site.yml vars/default.yml; do
	if [[ ! -f $file || ! -r $file ]]; then
		echo "ERROR: ansible/$file が読み込めません" >&2
		exit 1
	fi
done

if [[ $preflight == true ]]; then
	# --version の一時ファイルで ~/.ansible や Python のキャッシュを作らない。
	export ANSIBLE_LOCAL_TEMP="${TMPDIR:-/tmp}" PYTHONDONTWRITEBYTECODE=1
elif ! command -v ansible >/dev/null && ! command -v ansible-playbook >/dev/null; then
	sudo apt-get update
	sudo apt-get install -y ansible
fi

# hosts/local で固定した Python と両方の CLI を確認する。
if [[ ! -x /usr/bin/python3 ]]; then
	echo "ERROR: /usr/bin/python3 が実行できません" >&2
	exit 1
fi
for tool in ansible ansible-playbook; do
	if ! command -v "$tool" >/dev/null; then
		echo "ERROR: $tool が見つかりません。Ansible の導入状況と PATH を確認してください" >&2
		exit 1
	fi
	# pip で入れた古い版が apt 版を隠し、ImportError になることがある。
	if ! "$tool" --version; then
		echo "ERROR: $(command -v "$tool") が実行できません。pip 版と apt 版の競合を確認してください" >&2
		exit 1
	fi
done

if [[ $preflight == true ]]; then
	echo "事前確認 OK（Playbook 未実行）"
	exit 0
fi

echo "#### Exec Ansible ####"
current_user=$(whoami)
exec ansible-playbook -i ./hosts/local \
	--extra-vars "ansible_exec_user=$current_user" \
	--extra-vars "ansible_exec_user_home=$HOME" \
	./site.yml "$@"
