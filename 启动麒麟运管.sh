#!/bin/bash
# 麒麟运管 启动器（x86_64 / ARM64 / LoongArch 通用）
#   用法：双击本文件，或终端执行 bash 启动麒麟运管.sh
#         bash 启动麒麟运管.sh --no-root     用标准权限启动（只看不改，排障用）
#         bash 启动麒麟运管.sh --self-test   自检模式（无界面，验证程序可用）
#
# 说明：
#   1) 按当前机器架构自动选择同目录下的可执行文件：
#      优先「麒麟运管-<架构>」（如 麒麟运管-aarch64），其次「麒麟运管」单文件；
#      如果找到的二进制架构与本机不一致（例如把 x86_64 文件带到飞腾 ARM 机器上），
#      会自动改用「源码/麒麟运管.py」运行。
#   2) 默认「打开即最高权限」。提权由程序自己完成，顺序是
#      sudo 免密（装过 --nopasswd 时无感） -> pkexec 麒麟认证框 -> 图形 sudo 密码框，
#      三种都不可用时才会退到标准权限并给出提示。
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$HERE" || exit 1

SRC="$HERE/源码/麒麟运管.py"
HOST_ARCH="$(uname -m)"

# 弹窗 + 终端输出（图形双击启动时终端可能看不到，避免“点了没反应”）
show_error() {
    echo "$1" >&2
    if [ -n "${DISPLAY:-}" ]; then
        if command -v zenity >/dev/null 2>&1 && zenity --error --title="麒麟运管" --width=480 --text="$1" 2>/dev/null; then
            return 0
        fi
        if command -v kdialog >/dev/null 2>&1 && kdialog --title "麒麟运管" --error "$1" 2>/dev/null; then
            return 0
        fi
        if command -v xmessage >/dev/null 2>&1 && xmessage -center "$1" 2>/dev/null; then
            return 0
        fi
        if command -v python3 >/dev/null 2>&1; then
            python3 - "$1" <<'PY' 2>/dev/null && return 0
import sys
try:
    import tkinter as tk
    from tkinter import messagebox
    root = tk.Tk()
    root.withdraw()
    messagebox.showerror("麒麟运管", sys.argv[1])
except Exception:
    sys.exit(1)
PY
        fi
    fi
}

# 读取 ELF 文件的 CPU 架构（e_machine 在文件偏移 18 处，占 2 字节）
elf_arch() {
    [ -f "$1" ] || return 1
    local magic m
    magic="$(od -An -t x1 -N 4 "$1" 2>/dev/null | tr -d ' \n')"
    if [ "$magic" != "7f454c46" ]; then
        echo "非ELF"
        return 0
    fi
    m="$(od -An -t u2 -j 18 -N 2 "$1" 2>/dev/null | tr -d ' ')"
    case "$m" in
        62)  echo "x86_64" ;;
        183) echo "aarch64" ;;
        258) echo "loongarch64" ;;
        *)   echo "unknown($m)" ;;
    esac
}

SELF_TEST=0
for arg in "$@"; do
    case "$arg" in
        --self-test) SELF_TEST=1 ;;
        --no-root|--no-elevate) export KYLINOPS_NO_ELEVATE=1 ;;
    esac
done

if [ "$SELF_TEST" = "1" ]; then
    export QT_QPA_PLATFORM=offscreen
    export KYLINOPS_SELFTEST=1
    export KYLINOPS_NO_ELEVATE=1
fi

# 选择本机架构可用的二进制：优先 麒麟运管-<架构>，其次 麒麟运管
APP=""
BIN_ARCH=""
for cand in "$HERE/麒麟运管-$HOST_ARCH" "$HERE/麒麟运管"; do
    [ -f "$cand" ] || continue
    if [ ! -x "$cand" ]; then
        chmod +x "$cand" 2>/dev/null
    fi
    arch="$(elf_arch "$cand")"
    if [ "$arch" = "$HOST_ARCH" ]; then
        APP="$cand"
        BIN_ARCH="$arch"
        break
    fi
    if [ -z "$BIN_ARCH" ]; then
        BIN_ARCH="$arch"
    fi
done

if [ -z "$APP" ] && [ -n "$BIN_ARCH" ]; then
    echo "提示：找到的可执行文件是 ${BIN_ARCH} 架构，当前机器是 $HOST_ARCH，改用源码运行。" >&2
fi

if [ -n "$APP" ]; then
    exec "$APP" "$@"
fi

# 没有本机架构的二进制 -> 用源码运行
if [ ! -f "$SRC" ]; then
    show_error "无法运行：当前机器是 $HOST_ARCH，同目录没有匹配的可执行文件，也找不到源码文件：
$SRC

请把完整的「源码」文件夹放在本脚本同一目录；
或在终端运行  bash 构建可执行文件.sh  构建本机架构版本。"
    exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
    show_error "无法运行：本机没有 python3。请先安装 python3 和 python3-pyqt5。"
    exit 1
fi
if ! python3 -c "import PyQt5.QtWidgets" >/dev/null 2>&1; then
    echo "缺少图形界面依赖 PyQt5，正在尝试安装（需要管理员权限）…" >&2
    if command -v pkexec >/dev/null 2>&1 && pkexec apt-get install -y python3-pyqt5; then
        :
    elif sudo -n apt-get install -y python3-pyqt5 2>/dev/null; then
        :
    elif sudo apt-get install -y python3-pyqt5; then
        :
    else
        show_error "缺少图形界面依赖 PyQt5，无法启动界面。
请在终端执行（需联网或配置系统安装源）：
sudo apt install -y python3-pyqt5
装好后再启动麒麟运管。"
        exit 1
    fi
fi
exec python3 "$SRC" "$@"