#!/usr/bin/env bash
# 只读盘点当前 Unix / WSL / macOS 环境，向标准输出打印一览表 Markdown。
#   bash scripts/overview.sh
#   bash scripts/overview.sh --env WSL

set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SKILL_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
CATALOG="$SKILL_DIR/catalog.conf"

REQUESTED=""
if [ "${1:-}" = "--env" ]; then
  shift
  REQUESTED="${*:-}"
fi

# 非登录 shell 也要能看到用户级命令。
export PATH="$HOME/.local/bin:$PATH"
if [ -d "$HOME/.nvm/versions/node" ]; then
  for nvm_bin in "$HOME/.nvm/versions/node/"*/bin; do
    [ -d "$nvm_bin" ] && PATH="$nvm_bin:$PATH"
  done
fi

SECTIONS="系统
运行时
包管理器
命令行工具
容器
编辑器
其他"

trim() {
  local s=${1-}
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

detect_kind() {
  case "$(uname -s 2>/dev/null || true)" in
    Darwin) printf 'macOS' ;;
    Linux)
      if [ -n "${WSL_DISTRO_NAME:-}" ]; then
        printf 'WSL'
      else
        printf 'Linux'
      fi
      ;;
    *) printf 'Linux' ;;
  esac
}

session_label() {
  local kind=$1
  if [ "$kind" = "WSL" ]; then
    printf 'WSL / %s' "${WSL_DISTRO_NAME:-WSL}"
  else
    printf '%s' "$kind"
  fi
}

interpret_request() {
  local requested=$1
  local kind=$2
  [ -z "$requested" ] && return 0
  local lower
  lower=$(printf '%s' "$requested" | tr '[:upper:]' '[:lower:]')
  case "$lower" in
    *windows*|*win32*)
      printf '找不到环境: %s\n' "$requested"
      exit 2
      ;;
    *macos*|*darwin*)
      if [ "$kind" != "macOS" ]; then
        printf '找不到环境: %s\n' "$requested"
        exit 2
      fi
      ;;
    *linux*)
      if [ "$kind" != "Linux" ]; then
        printf '找不到环境: %s\n' "$requested"
        exit 2
      fi
      ;;
    *wsl*|*ubuntu*)
      if [ "$kind" != "WSL" ]; then
        printf '找不到环境: %s\n' "$requested"
        exit 2
      fi
      if [ -n "${WSL_DISTRO_NAME:-}" ]; then
        case "$lower" in
          *ubuntu*)
            local distro_lower
            distro_lower=$(printf '%s' "$WSL_DISTRO_NAME" | tr '[:upper:]' '[:lower:]')
            case "$lower" in
              *"$distro_lower"*) ;;
              *wsl*) ;;
              *)
                printf '找不到环境: %s\n' "$requested"
                exit 2
                ;;
            esac
            ;;
        esac
      fi
      ;;
    *)
      printf '找不到环境: %s\n' "$requested"
      exit 2
      ;;
  esac
}

extract_version() {
  local text=$1
  local first
  first=$(printf '%s\n' "$text" | awk 'NF { print; exit }')
  if [ -z "$first" ]; then
    printf '-'
    return
  fi
  local ver
  ver=$(printf '%s\n' "$first" | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?([.-][A-Za-z0-9]+)?' | head -n 1)
  if [ -n "$ver" ]; then
    printf '%s' "$ver"
  else
    printf '%s' "$first" | cut -c 1-80
  fi
}

find_all() {
  local cmd=$1
  type -ap "$cmd" 2>/dev/null || true
}

canonical() {
  local p=$1
  if command -v realpath >/dev/null 2>&1; then
    realpath "$p" 2>/dev/null || printf '%s' "$p"
  else
    printf '%s' "$p"
  fi
}

source_for() {
  local exe=$1
  if command -v dpkg-query >/dev/null 2>&1; then
    local owned
    owned=$(dpkg-query -S "$exe" 2>/dev/null || true)
    if [ -n "$owned" ]; then
      printf '%s' "${owned%%:*}"
      return
    fi
  fi
  case "$exe" in
    *nvm*) printf 'nvm' ;;
    */.local/bin/*) printf '~/.local/bin' ;;
    *) printf 'PATH' ;;
  esac
}

read_version() {
  local exe=$1
  local args=$2
  local flags=$3
  case "$flags" in
    *mnt-skip-version*)
      case "$exe" in
        /mnt/*) printf '-' ; return ;;
      esac
      ;;
  esac
  local out
  # shellcheck disable=SC2086
  out=$("$exe" $args 2>&1 || true)
  extract_version "$out"
}

escape_cell() {
  printf '%s' "$1" | sed 's/|/\\|/g'
}

print_table_header() {
  printf '| 名称 | 版本 | 路径 | 来路 |\n'
  printf '| --- | --- | --- | --- |\n'
}

KIND=$(detect_kind)
interpret_request "$REQUESTED" "$KIND"
LABEL=$(session_label "$KIND")

if [ ! -f "$CATALOG" ]; then
  printf '找不到配置: %s\n' "$CATALOG" >&2
  exit 1
fi

# Collect catalog rows into temp files under the process temp dir.
TMPDIR_OVERVIEW=$(mktemp -d "${TMPDIR:-/tmp}/env-overview.XXXXXX")
trap 'rm -rf "$TMPDIR_OVERVIEW"' EXIT

FOUND_FILE="$TMPDIR_OVERVIEW/found"
: > "$FOUND_FILE"

collect_section() {
  local section=$1
  local out=$2
  : > "$out"
  while IFS='|' read -r type sec name cmds vargs flags || [ -n "${type:-}" ]; do
    type=$(trim "${type:-}")
    case "$type" in
      ''|\#*) continue ;;
    esac
    [ "$type" = "item" ] || continue
    [ "$(trim "$sec")" = "$section" ] || continue
    name=$(trim "$name")
    cmds=$(trim "$cmds")
    vargs=$(trim "$vargs")
    flags=$(trim "${flags:-}")
    local seen=""
    local cmd
    IFS=',' read -r -a cmd_arr <<< "$cmds"
    for cmd in "${cmd_arr[@]}"; do
      cmd=$(trim "$cmd")
      [ -n "$cmd" ] || continue
      local exe
      while IFS= read -r exe; do
        [ -n "$exe" ] || continue
        if [ "$KIND" = "WSL" ] && [ "$section" != "编辑器" ]; then
          case "$exe" in
            /mnt/*) continue ;;
          esac
        fi
        local key
        key=$(canonical "$exe")
        case " $seen " in
          *" $key "*) continue ;;
        esac
        seen="$seen $key"
        local version source
        version=$(read_version "$exe" "$vargs" "$flags")
        source=$(source_for "$exe")
        printf '| %s | %s | %s | %s |\n' \
          "$(escape_cell "$name")" \
          "$(escape_cell "$version")" \
          "$(escape_cell "$exe")" \
          "$(escape_cell "$source")" >> "$out"
        printf '%s\n' "$name" >> "$FOUND_FILE"
      done < <(find_all "$cmd")
    done
  done < "$CATALOG"
}

found_has() {
  grep -Fxq "$1" "$FOUND_FILE"
}

missing_for() {
  local section=$1
  local names=""
  while IFS='|' read -r type sec miss_name found_name dep || [ -n "${type:-}" ]; do
    type=$(trim "${type:-}")
    case "$type" in
      ''|\#*) continue ;;
    esac
    [ "$(trim "$sec")" = "$section" ] || continue
    miss_name=$(trim "$miss_name")
    found_name=$(trim "$found_name")
    dep=$(trim "${dep:-}")
    if [ "$type" = "miss" ]; then
      if ! found_has "$found_name"; then
        names="${names:+$names, }$miss_name"
      fi
    elif [ "$type" = "miss-if" ]; then
      if found_has "$dep" && ! found_has "$found_name"; then
        names="${names:+$names, }$miss_name"
      fi
    fi
  done < "$CATALOG"
  printf '%s' "$names"
}

system_rows() {
  if [ "$KIND" = "macOS" ]; then
    local ver
    ver=$(sw_vers -productVersion 2>/dev/null || uname -r)
    printf '| macOS | %s | - | 系统 |\n' "$(escape_cell "$ver")"
    return
  fi
  local pretty=""
  if [ -f /etc/os-release ]; then
    pretty=$(awk -F= '/^PRETTY_NAME=/ { gsub(/^"/, "", $2); gsub(/"$/, "", $2); print $2; exit }' /etc/os-release)
  fi
  [ -n "$pretty" ] || pretty=$(uname -r)
  if [ "$KIND" = "WSL" ]; then
    printf '| WSL | %s | - | 系统 |\n' "$(escape_cell "$(uname -r)")"
    printf '| %s | %s | - | 系统 |\n' "$(escape_cell "${WSL_DISTRO_NAME:-WSL}")" "$(escape_cell "$pretty")"
  else
    printf '| Linux | %s | - | 系统 |\n' "$(escape_cell "$pretty")"
  fi
}

printf '# 环境一览表\n\n'
printf '当前环境: %s\n\n' "$LABEL"

while IFS= read -r section; do
  [ -n "$section" ] || continue
  printf '## %s\n\n' "$section"
  print_table_header
  if [ "$section" = "系统" ]; then
    system_rows
  else
    local_out="$TMPDIR_OVERVIEW/$section.rows"
    if collect_section "$section" "$local_out"; then
      cat "$local_out"
    else
      printf '| 查询失败 | - | - | - |\n'
    fi
  fi
  printf '\n'
  if [ "$section" != "系统" ]; then
    miss=$(missing_for "$section")
    if [ -n "$miss" ]; then
      printf '未安装: %s\n\n' "$miss"
    fi
  fi
done <<< "$SECTIONS"
