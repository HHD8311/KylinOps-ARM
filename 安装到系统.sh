#!/bin/bash
# 把麒麟运管安装到系统：/opt/kylinops + 应用菜单图标 + kylinops 命令
#
# 用法：
#   bash 安装到系统.sh              安装（默认：打开即最高权限，不再问密码）
#   bash 安装到系统.sh --ask        安装，但每次启动都用麒麟认证框问一次密码（更保守）
#   bash 安装到系统.sh --remove     卸载（含 sudoers 规则）
#
# 默认会在 /etc/sudoers.d/ 写入一条只针对本程序的免密规则：
#   %sudo ALL=(root) NOPASSWD: SETENV: /usr/local/bin/kylinops-root
# 它只放行这一个入口，不是把整个 sudo 变成免密；不需要时用 --ask 安装或直接卸载。
set -e
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TARGET="/opt/kylinops"
WRAPPER="/usr/local/bin/kylinops-root"
SUDOERS="/etc/sudoers.d/kylinops"
ASK=0

for a in "$@"; do
    case "$a" in
        --ask) ASK=1 ;;
        --remove) REMOVE=1 ;;
    esac
done

run_root() {
    if [ "$(id -u)" = "0" ]; then
        bash -c "$1"
    else
        pkexec bash -c "$1"
    fi
}

if [ -n "$REMOVE" ]; then
    run_root "rm -rf '$TARGET' /usr/share/applications/kylinops.desktop /usr/local/bin/kylinops-root '$SUDOERS' /usr/bin/kylinops"
    echo "已卸载麒麟运管（程序目录、菜单项、免密规则都已删除）"
    exit 0
fi

echo "安装到 $TARGET …"
run_root "rm -rf '$TARGET' && mkdir -p '$TARGET' && cp -a '$HERE/.' '$TARGET/' \
&& if [ -f '$TARGET/dist/麒麟运管' ] && [ ! -f '$TARGET/麒麟运管' ]; then cp -f '$TARGET/dist/麒麟运管' '$TARGET/麒麟运管'; fi \
&& chmod +x '$TARGET'/麒麟运管* '$TARGET/启动麒麟运管.sh' 2>/dev/null || true"

# 提权入口：sudo 只认这一个 root 属主的包装脚本，避免在 sudoers 里写中文路径
run_root "cat > '$WRAPPER' <<'EOS'
#!/bin/bash
# 麒麟运管 root 入口（由安装脚本生成，sudo 免密规则只放行本文件）
# 走启动器而不是直接执行二进制：启动器会按本机架构选择二进制或源码（兼容 ARM/LoongArch）
exec bash '$TARGET/启动麒麟运管.sh' \"\$@\"
EOS
chmod 755 '$WRAPPER'"

if [ "$ASK" = "1" ]; then
    run_root "rm -f '$SUDOERS'"
    echo "已按 --ask 安装：每次启动弹麒麟认证框（pkexec），需要输入管理员密码。"
else
    run_root "cat > '$SUDOERS' <<'EOS'
# 麒麟运管：仅放行本程序的 root 入口（NOPASSWD），移除本文件即恢复询问密码
%sudo ALL=(root) NOPASSWD: SETENV: $WRAPPER
EOS
chmod 440 '$SUDOERS'
visudo -c -f '$SUDOERS' >/dev/null || { rm -f '$SUDOERS'; echo '免密规则校验失败，已放弃写入'; }"
    echo "已写入免密规则：打开麒麟运管直接是最高权限，不再弹密码框。"
fi

DESKTOP="[Desktop Entry]
Type=Application
Version=1.0
Name=麒麟运管
Name[zh_CN]=麒麟运管
GenericName=桌面运维工具箱
Comment=共享管家 / 网络 / 打印 / 日志 / 修复 一体化运维工具（银河麒麟 V10 适配）
Exec=bash $TARGET/启动麒麟运管.sh
Icon=$TARGET/图标.png
Terminal=false
Categories=System;Utility;Settings;
Keywords=kylin;ops;samba;share;运维;共享;
StartupNotify=true
"

run_root "cat > /usr/share/applications/kylinops.desktop <<'EOF'
$DESKTOP
EOF
chmod 644 /usr/share/applications/kylinops.desktop
ln -sf '$TARGET/启动麒麟运管.sh' /usr/bin/kylinops"

echo "完成。应用菜单里搜索「麒麟运管」即可启动；终端也可以直接执行： kylinops"
echo
echo "提示：麒麟 kysec 执行保护开启时，首次运行会弹出「是否允许执行」，允许一次即可。"
echo "      卸载：bash 安装到系统.sh --remove"
