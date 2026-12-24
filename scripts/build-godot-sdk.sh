#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly REPO_ROOT
readonly ADDON_ROOT="${REPO_ROOT}/godot/addons/popgun"
readonly BIN_ROOT="${ADDON_ROOT}/bin"

usage() {
  printf 'Usage: %s [--debug|--release] [--target <triple>]\n' "$0" >&2
  exit 2
}

sync_addon_to_game_project() {
  local project_dir="$1"
  local dest_addon="${project_dir}/addons/popgun"
  if [[ -d "${project_dir}" ]]; then
    rm -rf "${dest_addon}"
    mkdir -p "${project_dir}/addons"
    cp -R "${ADDON_ROOT}" "${dest_addon}"
    if [[ -f "${REPO_ROOT}/assets/brand/popgun-multiplayer-server-icon.png" && ! -f "${project_dir}/icon.png" ]]; then
      cp "${REPO_ROOT}/assets/brand/popgun-multiplayer-server-icon.png" "${project_dir}/icon.png"
    fi
    printf 'Synced addon to %s\n' "${dest_addon}"
  fi
}

main() {
  local profile="debug"
  local target_triple=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --debug)
        profile="debug"
        shift
        ;;
      --release)
        profile="release"
        shift
        ;;
      --target)
        if [[ $# -lt 2 || -z "${2:-}" ]]; then
          usage
        fi
        target_triple="$2"
        shift 2
        ;;
      *)
        usage
        ;;
    esac
  done

  if ! command -v cargo >/dev/null 2>&1; then
    printf 'error: cargo is required to build sdk-godot\n' >&2
    exit 1
  fi

  local -a cargo_args=(build --manifest-path "${REPO_ROOT}/Cargo.toml" -p sdk-godot)
  if [[ "${profile}" == "release" ]]; then
    cargo_args+=(--release)
  fi
  if [[ -n "${target_triple}" ]]; then
    cargo_args+=(--target "${target_triple}")
  fi

  local target_root="${CARGO_TARGET_DIR:-${REPO_ROOT}/target}"
  local target_dir="${target_root}/${profile}"
  if [[ -n "${target_triple}" ]]; then
    target_dir="${target_root}/${target_triple}/${profile}"
  fi

  local host_os
  host_os="$(uname -s)"
  local platform=""
  if [[ -n "${target_triple}" ]]; then
    case "${target_triple}" in
      *apple-darwin*)
        platform="macos"
        ;;
      *linux*)
        platform="linux"
        ;;
      *windows*)
        platform="windows"
        ;;
      *)
        printf 'error: unsupported target triple: %s\n' "${target_triple}" >&2
        exit 1
        ;;
    esac
  else
    case "${host_os}" in
      Darwin)
        platform="macos"
        ;;
      Linux)
        platform="linux"
        ;;
      MINGW*|MSYS*|CYGWIN*)
        platform="windows"
        ;;
      *)
        printf 'error: unsupported host OS: %s\n' "${host_os}" >&2
        exit 1
        ;;
    esac
  fi

  local lib_name=""
  case "${platform}" in
    macos)
      lib_name="libsdk_godot.dylib"
      ;;
    linux)
      lib_name="libsdk_godot.so"
      ;;
    windows)
      lib_name="sdk_godot.dll"
      ;;
  esac

  printf 'Building sdk-godot (%s, %s)...\n' "${profile}" "${platform}"
  cargo "${cargo_args[@]}"

  local src_lib="${target_dir}/${lib_name}"
  if [[ ! -f "${src_lib}" ]]; then
    printf 'error: expected build artifact not found: %s\n' "${src_lib}" >&2
    exit 1
  fi

  local dst_dir="${BIN_ROOT}/${platform}"
  mkdir -p "${dst_dir}"
  cp -f "${src_lib}" "${dst_dir}/${lib_name}"
  if [[ "${platform}" == "macos" && "${host_os}" == "Darwin" ]] && command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "${dst_dir}/${lib_name}" >/dev/null
  fi
  printf 'Installed %s\n' "${dst_dir}/${lib_name}"

  if [[ -d "${REPO_ROOT}/build/game" ]]; then
    sync_addon_to_game_project "${REPO_ROOT}/build/game"
    sync_addon_to_game_project "${REPO_ROOT}/build/game/fps"
    sync_addon_to_game_project "${REPO_ROOT}/build/game/survival"
  fi
}

main "$@"
