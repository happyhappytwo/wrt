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
