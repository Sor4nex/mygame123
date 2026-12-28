#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
port="${RIFT_PORT:-7777}"
count="${RIFT_ENEMIES:-}"
if [[ ! "$port" =~ ^[1-9][0-9]{0,4}$ ]] || (( port > 65535 )); then
    echo "RIFT_PORT must be a UDP port from 1 to 65535." >&2
    exit 2
fi
mode="${RIFT_MODE:-}"
if [[ -z "$mode" ]]; then
    mode=$([[ -n "$count" ]] && echo sandbox || echo waves)
fi
args=()
case "$mode" in
    waves)
        if [[ -n "$count" ]]; then echo "RIFT_ENEMIES is only available with RIFT_MODE=sandbox." >&2; exit 2; fi ;;
    endless)
        if [[ -n "$count" ]]; then echo "RIFT_ENEMIES is only available with RIFT_MODE=sandbox." >&2; exit 2; fi
        args+=(--endless) ;;
    sandbox)
        case "$count" in
            ''|200) args+=(--sandbox) ;;
            500) args+=(--sandbox --500) ;;
            *) echo "RIFT_ENEMIES must be 200 or 500." >&2; exit 2 ;;
        esac ;;
    *) echo "RIFT_MODE must be waves, endless or sandbox." >&2; exit 2 ;;
esac

if [[ -n "${GODOT_BIN:-}" ]]; then
    engine="$GODOT_BIN"
else
    case "$(uname -s):$(uname -m)" in
        Linux:x86_64)
            arch=x86_64
            checksum=5bccbed65a94b82c7c319fdb15719ee8113a6e503976cc54e16f1c61fe95f3d74e5e40b8449b5bb89ff7f424574c20af01a4f5ef08b389e4dc338b245185b0b9 ;;
        Linux:aarch64|Linux:arm64)
            arch=arm64
            checksum=9d55e9cdccaa4b6528d0b39824d51c47987667babffbab7f83b05fba2ece842a59752b84128332421c9d261fe06846b88480f3b0171af255ea99383d3bc96b2c ;;
        *) echo "Use Linux x86_64 or ARM64, or set GODOT_BIN to a Godot 4.5.1 executable." >&2; exit 2 ;;
    esac
    release="Godot_v4.5.1-stable_linux.$arch"
    mkdir -p -- "$root/.engine"
    engine="$root/.engine/$release"
    if [[ ! -x "$engine" ]]; then
        download="$(mktemp -d "$root/.engine/download.XXXXXXXX")"
        trap 'rm -f -- "$download/$release.zip" "$download/$release"; rmdir -- "$download"' EXIT
        curl --fail --location --silent --show-error --retry 2 \
            "https://github.com/godotengine/godot-builds/releases/download/4.5.1-stable/$release.zip" \
            --output "$download/$release.zip"
        printf '%s  %s\n' "$checksum" "$download/$release.zip" | sha512sum -c -
        unzip -q "$download/$release.zip" -d "$download"
        chmod +x "$download/$release"
        mv -f -- "$download/$release" "$engine"
        rm -f -- "$download/$release.zip"
        rmdir -- "$download"
        trap - EXIT
    fi
fi

exec "$engine" --headless --path "$root" -- --dedicated "--port=$port" "${args[@]}"
