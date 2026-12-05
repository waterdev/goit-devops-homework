#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

as_root() {
    if (( EUID == 0 )); then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        fail 'Installing system packages requires root or sudo.'
    fi
}

apt_updated=false
update_apt() {
    if [[ $apt_updated == false ]]; then
        as_root apt-get update
        apt_updated=true
    fi
}

install_packages() {
    update_apt
    as_root apt-get install -y "$@"
}

has_package() {
    LC_ALL=C apt-cache policy "$1" | awk '
        $1 == "Candidate:" && $2 != "(none)" { found = 1 }
        END { exit !found }
    '
}

has_docker_ce_cli() {
    [[ $(dpkg-query -W -f='${db:Status-Status}' docker-ce-cli 2>/dev/null) == installed ]]
}

has_supported_python() {
    "$1" -c 'import sys; raise SystemExit(sys.version_info < (3, 9))' >/dev/null 2>&1
}

has_compose() {
    docker compose version >/dev/null 2>&1 || docker-compose --version >/dev/null 2>&1
}

[[ -r /etc/os-release ]] || fail 'Cannot identify the Linux distribution.'
# shellcheck source=/etc/os-release
source /etc/os-release
case ${ID:-} in
    ubuntu|debian) ;;
    *) fail 'This script requires Ubuntu or Debian.' ;;
esac

python=python3
if ! has_supported_python "$python"; then
    python=/usr/bin/python3
    if ! has_supported_python "$python"; then
        install_packages python3
        has_supported_python "$python" || fail 'Python 3.9 or newer is required. Use Ubuntu 22.04+, Debian 11+, or put a compatible python3 on PATH.'
    fi
fi

if ! docker --version >/dev/null 2>&1; then
    install_packages docker.io
    if ! docker --version >/dev/null 2>&1; then
        # Debian can package the client separately as a recommendation.
        install_packages docker-cli
    fi
fi

if ! has_compose; then
    update_apt
    if has_docker_ce_cli; then
        # Use the matching plugin for an existing Docker CE installation.
        install_packages docker-compose-plugin
    elif has_package docker-compose-v2; then
        install_packages docker-compose-v2
    else
        install_packages docker-compose
    fi
fi

venv_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/.venv"
venv_python="$venv_dir/bin/python"
django_python="$python"

if ! "$python" -c 'import django' >/dev/null 2>&1; then
    django_python="$venv_python"
    if ! has_supported_python "$venv_python" || ! "$venv_python" -m pip --version >/dev/null 2>&1; then
        if ! "$python" -m ensurepip --version >/dev/null 2>&1; then
            install_packages python3-venv
            if ! "$python" -m ensurepip --version >/dev/null 2>&1; then
                python=/usr/bin/python3
                has_supported_python "$python" || fail 'Creating the virtual environment requires Python 3.9 or newer with venv.'
            fi
        fi
        "$python" -m venv "$venv_dir"
    fi

    if ! "$venv_python" -c 'import django' >/dev/null 2>&1; then
        # pip selects a release compatible with the interpreter's Python version.
        "$venv_python" -m pip install Django
    fi
fi

printf '\nInstalled tools:\n'
docker --version
docker compose version 2>/dev/null || docker-compose --version
"$django_python" --version
printf 'Django %s\n' "$("$django_python" -m django --version)"
