#!/usr/bin/env bash

set -e

source /etc/profile
BASE_PATH=$(cd $(dirname $0) && pwd)

Dev=$1
Build_Mod=$2

CONFIG_FILE="$BASE_PATH/deconfig/$Dev.config"
INI_FILE="$BASE_PATH/compilecfg/$Dev.ini"

if [[ ! -f $CONFIG_FILE ]]; then
    echo "Config not found: $CONFIG_FILE"
    exit 1
fi

if [[ ! -f $INI_FILE ]]; then
    echo "INI file not found: $INI_FILE"
    exit 1
fi

read_ini_by_key() {
    local key=$1
    awk -F"=" -v key="$key" '$1 == key {print $2}' "$INI_FILE"
}

REPO_URL=$(read_ini_by_key "REPO_URL")
REPO_BRANCH=$(read_ini_by_key "REPO_BRANCH")
REPO_BRANCH=${REPO_BRANCH:-main}
BUILD_DIR=$(read_ini_by_key "BUILD_DIR")
COMMIT_HASH=$(read_ini_by_key "COMMIT_HASH")
COMMIT_HASH=${COMMIT_HASH:-none}

$BASE_PATH/update.sh "$REPO_URL" "$REPO_BRANCH" "$BASE_PATH/$BUILD_DIR" "$COMMIT_HASH"

# 仅 zn_m2_libwrt 的 LibWrt 源仓库：把 SSH 横幅的 LibWrt 品牌换成 OpenWrt（源仓库不动）
# RTL9617C 源仓库为 ImmortalWrt 品牌，保留其原始横幅
if [[ $Dev == "zn_m2_libwrt" && $REPO_URL != *rtl9617c-immortalwrt* ]]; then
    cat > "$BASE_PATH/$BUILD_DIR/package/base-files/files/etc/banner" <<'OWRT_BANNER'
  _______                     ________        __
 |       |.-----.-----.-----.|  |  |  |.----.|  |_
 |   -   ||  _  |  -__|     ||  |  |  ||   _||   _|
 |_______||   __|_____|__|__||________||__|  |____|
          |__| W I R E L E S S   F R E E D O M
 -----------------------------------------------------
 %D %V, %C
 -----------------------------------------------------
OWRT_BANNER
    sed -i '/^VERSION_DIST:=/ s/LibWrt/OpenWrt/' "$BASE_PATH/$BUILD_DIR/include/version.mk"
fi

\cp -f "$CONFIG_FILE" "$BASE_PATH/$BUILD_DIR/.config"

cd "$BASE_PATH/$BUILD_DIR"
make defconfig

# 校验 istore 链路是否被 defconfig 真正选中，避免"编译成功但插件未编入"
if grep -q "^CONFIG_PACKAGE_luci-app-store=y" "$CONFIG_FILE"; then
    ISTORE_SYMS="PACKAGE_taskd PACKAGE_luci-lib-taskd PACKAGE_luci-lib-xterm PACKAGE_quickstart PACKAGE_luci-app-quickstart PACKAGE_luci-app-store PACKAGE_luci-app-istorex"
    echo "---- istore 配置检查 ----"
    grep -m1 '^CONFIG_TARGET_ARCH_PACKAGES=' .config || echo "ARCH: 未定义"
    missing=""
    for sym in $ISTORE_SYMS; do
        line=$(grep -m1 -E "^(CONFIG_${sym}=|# CONFIG_${sym} is not set)" .config || true)
        echo "${sym}: ${line:-<未出现在 .config>}"
        if [[ $line != "CONFIG_${sym}=y" ]]; then
            missing="$missing $sym"
        fi
    done
    echo "---- kconfig 文件 ----"
    if [[ -f tmp/.config-package.in ]]; then
        echo "  行数: $(wc -l < tmp/.config-package.in), config 条目: $(grep -c 'config PACKAGE_' tmp/.config-package.in)"
    else
        echo "  tmp/.config-package.in 不存在"
        ls tmp/ 2>/dev/null | head -10
    fi
    for sym in PACKAGE_taskd PACKAGE_luci-lib-xterm PACKAGE_luci-app-store PACKAGE_luci-app-istorex; do
        ln=$(grep -n "^[[:space:]]*config ${sym}\$" tmp/.config-package.in 2>/dev/null | head -1 | cut -d: -f1)
        if [[ -n $ln ]]; then
            echo "  [$sym] 定义于第 ${ln} 行:"
            sed -n "${ln},$((ln + 8))p" tmp/.config-package.in | sed 's/^/    /'
        else
            echo "  [$sym] 未在 kconfig 中定义"
        fi
    done
    echo "---- taskd Makefile ----"
    grep -n 'DEPENDS' package/feeds/small8/taskd/Makefile 2>/dev/null || echo "  未找到 Makefile"
    echo "---- small8 包目录 ----"
    ls -d package/feeds/small8/taskd package/feeds/small8/luci-lib-taskd package/feeds/small8/luci-app-store 2>/dev/null || echo "  small8 包目录缺失"
    if [[ -n $missing ]]; then
        echo "ERROR: 以下 istore 相关配置未被 defconfig 选中:$missing"
        exit 1
    fi
fi

if [[ $Build_Mod == "debug" ]]; then
    exit 0
fi

TARGET_DIR="$BASE_PATH/$BUILD_DIR/bin/targets"
if [[ -d $TARGET_DIR ]]; then
    find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.ubi" -o -name "*.itb" -o -name "*.manifest" -o -name "*efi.img.gz" -o -name "*.ipk" -o -name "*.apk" \) -exec rm -f {} +
fi

make download -j$(nproc)
make -j$(nproc) || make -j1 V=s

FIRMWARE_DIR="$BASE_PATH/firmware"
\rm -rf "$FIRMWARE_DIR"
mkdir -p "$FIRMWARE_DIR"
find "$TARGET_DIR" -type f \( -name "*.bin" -o -name "*.ubi" -o -name "*.itb" -o -name "*.manifest" -o -name "*efi.img.gz" \) -exec cp -f {} "$FIRMWARE_DIR/" \;
\rm -f "$BASE_PATH/firmware/Packages.manifest" 2>/dev/null

# 收集本次编译产出的插件包（ipk/apk）并打包，方便离线安装
PKG_DIR="$FIRMWARE_DIR/packages"
mkdir -p "$PKG_DIR"
find "$TARGET_DIR" -type f \( -name "*.ipk" -o -name "*.apk" \) -exec cp -f {} "$PKG_DIR/" \;
if [ -n "$(ls -A "$PKG_DIR" 2>/dev/null)" ]; then
    tar -czf "$FIRMWARE_DIR/packages.tar.gz" -C "$PKG_DIR" .
else
    rmdir "$PKG_DIR"
fi
