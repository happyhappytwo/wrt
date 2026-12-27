#!/usr/bin/env bash


set -e
set -o errexit
set -o errtrace

# 定义错误处理函数
error_handler() {
    echo "Error occurred in script at line: ${BASH_LINENO[0]}, command: '${BASH_COMMAND}'"
}

# 设置trap捕获ERR信号
trap 'error_handler' ERR

source /etc/profile
BASE_PATH=$(cd $(dirname $0) && pwd)

REPO_URL=$1
REPO_BRANCH=$2
BUILD_DIR=$3
COMMIT_HASH=$4

FEEDS_CONF="feeds.conf.default"
GOLANG_REPO="https://github.com/sbwml/packages_lang_golang"
GOLANG_BRANCH="27.x"
THEME_SET="argon"
LAN_ADDR="192.168.1.1"

clone_repo() {
    if [[ ! -d $BUILD_DIR ]]; then
        echo $REPO_URL $REPO_BRANCH
        git clone --depth 1 -b $REPO_BRANCH $REPO_URL $BUILD_DIR
    fi
}

clean_up() {
    cd $BUILD_DIR
    if [[ -f $BUILD_DIR/.config ]]; then
        \rm -f $BUILD_DIR/.config
    fi
    if [[ -d $BUILD_DIR/tmp ]]; then
        \rm -rf $BUILD_DIR/tmp
    fi
    if [[ -d $BUILD_DIR/logs ]]; then
        \rm -rf $BUILD_DIR/logs/*
    fi
}

reset_feeds_conf() {
    git fetch origin $REPO_BRANCH
    if [[ $COMMIT_HASH != "none" ]]; then
        # pin 到指定上游 commit：--depth 1 浅克隆只有 tip 对象，
        # 上游前进后直接 checkout 旧 sha 会失败，需先单独拉取该 commit
        git fetch --depth 1 origin $COMMIT_HASH
        git checkout $COMMIT_HASH
    else
        git reset --hard origin/$REPO_BRANCH
        git pull
    fi
    git clean -f -d
}

update_feeds() {
    # 删除注释行
    sed -i '/^#/d' "$BUILD_DIR/$FEEDS_CONF"

    # 检查并添加 small-package 源
    if ! grep -q "small-package" "$BUILD_DIR/$FEEDS_CONF"; then
        # 确保文件以换行符结尾
        [ -z "$(tail -c 1 "$BUILD_DIR/$FEEDS_CONF")" ] || echo "" >>"$BUILD_DIR/$FEEDS_CONF"
        echo "src-git small8 https://github.com/kenzok8/small-package" >>"$BUILD_DIR/$FEEDS_CONF"
    fi

    # 检查并添加 QModem 源（USB 4G/5G 模组管理）
    if ! grep -q "FUjr/QModem" "$BUILD_DIR/$FEEDS_CONF"; then
        [ -z "$(tail -c 1 "$BUILD_DIR/$FEEDS_CONF")" ] || echo "" >>"$BUILD_DIR/$FEEDS_CONF"
        echo "src-git qmodem https://github.com/FUjr/QModem.git;main" >>"$BUILD_DIR/$FEEDS_CONF"
    fi

    # 添加bpf.mk解决更新报错
    if [ ! -f "$BUILD_DIR/include/bpf.mk" ]; then
        touch "$BUILD_DIR/include/bpf.mk"
    fi

    # 更新 feeds
    ./scripts/feeds clean
    ./scripts/feeds update -a || true
}

remove_unwanted_packages() {
    local luci_packages=(
        
       "luci-theme-argon" 
       
    )
    local packages_net=(
    
        
        "chinadns-ng" 
        
    )
   # local small8_packages=(
   #     "ppp" "firewall" "dae" "daed" "daed-next" "libnftnl" "nftables" "dnsmasq"
   # )

    for pkg in "${luci_packages[@]}"; do
        \rm -rf ./feeds/luci/applications/$pkg
        \rm -rf ./feeds/luci/themes/$pkg
    done

    for pkg in "${packages_net[@]}"; do
        \rm -rf ./feeds/packages/net/$pkg
    done

   # for pkg in "${small8_packages[@]}"; do
   #     \rm -rf ./feeds/small8/$pkg
   # done

    if [[ -d ./package/istore ]]; then
        \rm -rf ./package/istore
    fi
}

update_golang() {
    if [[ -d ./feeds/packages/lang/golang ]]; then
        \rm -rf ./feeds/packages/lang/golang
        git clone $GOLANG_REPO -b $GOLANG_BRANCH ./feeds/packages/lang/golang
    fi
}

install_small8() {
    ./scripts/feeds install -p small8 -f xray-core xray-plugin dns2tcp dns2socks haproxy hysteria \
        naiveproxy shadowsocks-rust sing-box v2ray-core v2ray-geodata v2ray-geoview v2ray-plugin \
        tuic-client chinadns-ng ipt2socks tcping trojan-plus simple-obfs shadowsocksr-libev \
        luci-app-passwall alist luci-app-alist smartdns luci-app-smartdns v2dat mosdns luci-app-mosdns \
        adguardhome luci-app-adguardhome ddns-go luci-app-ddns-go taskd luci-lib-xterm luci-lib-taskd \
        luci-app-store quickstart luci-app-quickstart luci-app-istorex luci-app-cloudflarespeedtest \
        luci-theme-argon luci-app-argon-config netdata luci-app-netdata lucky luci-app-lucky luci-app-openclash mihomo \
        luci-app-mihomo luci-app-homeproxy UnblockNeteaseMusic luci-app-unblockmusic || true
}

install_feeds() {
    ./scripts/feeds update -i
    for dir in $BUILD_DIR/feeds/*; do
        # 检查是否为目录并且不以 .tmp 结尾，并且不是软链接
        if [ -d "$dir" ] && [[ ! "$dir" == *.tmp ]] && [ ! -L "$dir" ]; then
            if [[ $(basename "$dir") == "small8" ]]; then
                install_small8
            else
                ./scripts/feeds install -f -ap $(basename "$dir") || true
            fi
        fi
    done
}

#fix_default_set() {
    #修改默认主题
#    sed -i "s/luci-theme-bootstrap/luci-theme-$THEME_SET/g" $(find ./feeds/luci/collections/ -type f -name "Makefile")

#    install -m 755 -D "$BASE_PATH/patches/99_set_argon_primary" "$BUILD_DIR/package/base-files/files/etc/uci-defaults/99_set_argon_primary"

#    if [ -f $BUILD_DIR/package/emortal/autocore/files/tempinfo ]; then
#        if [ -f $BASE_PATH/patches/tempinfo ]; then
#            \cp -f $BASE_PATH/patches/tempinfo ./package/emortal/autocore/files/tempinfo
#        fi
#    fi
# }

 fix_miniupmpd() {
    local PKG_HASH=$(awk -F"=" '/^PKG_HASH:/ {print $2}' ./feeds/packages/net/miniupnpd/Makefile)
    if [[ $PKG_HASH == "fbdd5501039730f04a8420ea2f8f54b7df63f9f04cde2dc67fa7371e80477bbe" ]]; then
        if [[ -f $BASE_PATH/patches/400-fix_nft_miniupnp.patch ]]; then
            if [[ ! -d ./feeds/packages/net/miniupnpd/patches ]]; then
                mkdir -p ./feeds/packages/net/miniupnpd/patches
            fi
            \cp -f $BASE_PATH/patches/400-fix_nft_miniupnp.patch ./feeds/packages/net/miniupnpd/patches/
        fi
    fi
 }

#change_dnsmasq2full() {
#    if ! grep -q "dnsmasq-full" $BUILD_DIR/include/target.mk; then
#        sed -i 's/dnsmasq/dnsmasq-full/g' ./include/target.mk
#    fi
#}

#chk_fullconenat() {
#    if [ ! -d $BUILD_DIR/package/network/utils/fullconenat-nft ]; then
#        \cp -rf $BASE_PATH/fullconenat/fullconenat-nft $BUILD_DIR/package/network/utils
#    fi
#    if [ ! -d $BUILD_DIR/package/network/utils/fullconenat ]; then
#        \cp -rf $BASE_PATH/fullconenat/fullconenat $BUILD_DIR/package/network/utils
#    fi
#}

#fix_mk_def_depends() {
#    sed -i 's/libustream-mbedtls/libustream-openssl/g' $BUILD_DIR/include/target.mk 2>/dev/null
#    if [ -f $BUILD_DIR/target/linux/qualcommax/Makefile ]; then
 #       sed -i 's/wpad-basic-mbedtls/wpad-openssl/g' $BUILD_DIR/target/linux/qualcommax/Makefile
#    fi
#}

#add_wifi_default_set() {
#    local uci_dir="$BUILD_DIR/package/base-files/files/etc/uci-defaults"
#    local ipq_uci_dir="$BUILD_DIR/target/linux/qualcommax/ipq60xx/base-files/etc/uci-defaults"
#    if [ -f "$uci_dir/990_set-wireless.sh" ]; then
#        \rm -f "$uci_dir/990_set-wireless.sh"
#    fi
#    if [ -d "$ipq_uci_dir" ]; then
#        install -m 755 -D "$BASE_PATH/patches/992_set-wifi-uci.sh" "$ipq_uci_dir/992_set-wifi-uci.sh"
#    fi
# }

# update_default_lan_addr() {
#    local CFG_PATH="$BUILD_DIR/package/base-files/files/bin/config_generate"
#    if [ -f $CFG_PATH ]; then
#        sed -i 's/192\.168\.[0-9]*\.[0-9]*/'$LAN_ADDR'/g' $CFG_PATH
#    fi
# }



# remove_affinity_script() {
#    local affinity_script_path="$BUILD_DIR/target/linux/qualcommax/ipq60xx/base-files/etc/init.d/set-irq-affinity"
#    if [ -f "$affinity_script_path" ]; then
#        \rm -f "$affinity_script_path"
#    fi
#}

fix_build_for_openssl() {
    local makefile="$BUILD_DIR/package/libs/openssl/Makefile"

    if [[ -f "$makefile" ]]; then
        if ! grep -qP "^CONFIG_OPENSSL_SSL3" "$makefile"; then
            sed -i '/^ifndef CONFIG_OPENSSL_SSL3/i CONFIG_OPENSSL_SSL3 := y' "$makefile"
        fi
    fi
}

update_ath11k_fw() {
    local makefile="$BUILD_DIR/package/firmware/ath11k-firmware/Makefile"
    local new_mk="$BASE_PATH/patches/ath11k_fw.mk"

    if [ -d "$(dirname "$makefile")" ] && [ -f "$makefile" ]; then
        [ -f "$new_mk" ] && \rm -f "$new_mk"
        curl -L -o "$new_mk" https://raw.githubusercontent.com/youaokok/openwrt-66.x/refs/heads/main/package/firmware/ath11k-firmware/Makefile
        \mv -f "$new_mk" "$makefile"
    fi
}

fix_mkpkg_format_invalid() {
    if [[ $BUILD_DIR =~ "imm-nss" ]]; then
        if [ -f $BUILD_DIR/feeds/small8/v2ray-geodata/Makefile ]; then
            sed -i 's/VER)-\$(PKG_RELEASE)/VER)-r\$(PKG_RELEASE)/g' $BUILD_DIR/feeds/small8/v2ray-geodata/Makefile
        fi
        if [ -f $BUILD_DIR/feeds/small8/luci-lib-taskd/Makefile ]; then
            sed -i 's/>=1\.0\.3-1/>=1\.0\.3-r1/g' $BUILD_DIR/feeds/small8/luci-lib-taskd/Makefile
        fi
        if [ -f $BUILD_DIR/feeds/small8/luci-app-openclash/Makefile ]; then
            sed -i 's/PKG_RELEASE:=beta/PKG_RELEASE:=1/g' $BUILD_DIR/feeds/small8/luci-app-openclash/Makefile
        fi
        if [ -f $BUILD_DIR/feeds/small8/luci-app-quickstart/Makefile ]; then
            sed -i 's/PKG_VERSION:=0\.8\.16-1/PKG_VERSION:=0\.8\.16/g' $BUILD_DIR/feeds/small8/luci-app-quickstart/Makefile
            sed -i 's/PKG_RELEASE:=$/PKG_RELEASE:=1/g' $BUILD_DIR/feeds/small8/luci-app-quickstart/Makefile
        fi
        if [ -f $BUILD_DIR/feeds/small8/luci-app-store/Makefile ]; then
            sed -i 's/PKG_VERSION:=0\.1\.27-1/PKG_VERSION:=0\.1\.27/g' $BUILD_DIR/feeds/small8/luci-app-store/Makefile
            sed -i 's/PKG_RELEASE:=$/PKG_RELEASE:=1/g' $BUILD_DIR/feeds/small8/luci-app-store/Makefile
        fi
    fi
}

add_ax6600_led() {
    local target_dir="$BUILD_DIR/target/linux/qualcommax/ipq60xx/base-files"
    local initd_dir="$target_dir/etc/init.d"
    local sbin_dir="$target_dir/sbin"
    local athena_led_dir="$BUILD_DIR/package/emortal/luci-app-athena-led"

    if [ -d "$(dirname "$target_dir")" ] && [ -d "$initd_dir" ]; then
        cat <<'EOF' >"$initd_dir/start_screen"
#!/bin/sh /etc/rc.common

START=99

boot() {
    case $(board_name) in
    jdcloud,ax6600|\
    jdcloud,re-cs-02)
        ax6600_led >/dev/null 2>&1 &
        ;;
    esac
}
EOF
        chmod +x "$initd_dir/start_screen"
        mkdir -p "$sbin_dir"
        install -m 755 -D "$BASE_PATH/patches/ax6600_led" "$sbin_dir/ax6600_led"

        # 临时加一下
        install -m 755 -D "$BASE_PATH/patches/cpuusage" "$sbin_dir/cpuusage"
    fi

    \rm -rf $athena_led_dir 2>/dev/null
}

chanage_cpuusage() {
    local luci_dir="$BUILD_DIR/feeds/luci/modules/luci-base/root/usr/share/rpcd/ucode/luci"
    local imm_script1="$BUILD_DIR/package/base-files/files/etc/uci-defaults/993_set-nss-load.sh"
    local imm_script2="$BUILD_DIR/package/base-files/files/sbin/cpuusage"

    if [ -f $luci_dir ]; then
        sed -i "s#const fd = popen('top -n1 | awk \\\'/^CPU/ {printf(\"%d%\", 100 - \$8)}\\\'')#const cpuUsageCommand = access('/sbin/cpuusage') ? '/sbin/cpuusage' : 'top -n1 | awk \\\'/^CPU/ {printf(\"%d%\", 100 - \$8)}\\\''#g" $luci_dir
        sed -i '/cpuUsageCommand/a \\t\t\tconst fd = popen(cpuUsageCommand);' $luci_dir
    fi

    if [ -f "$imm_script1" ]; then
        \rm -f "$imm_script1"
    fi

    if [ -f "$imm_script2" ]; then
        \rm -f "$imm_script2"
    fi

    # 临时放一下，清理脚本
    find $BUILD_DIR/package/base-files/files/etc/uci-defaults/ -type f -name "9*.sh" -exec rm -f {} +
}



set_custom_task() {
    local sh_dir="$BUILD_DIR/package/base-files/files/etc/init.d"
    cat <<'EOF' >"$sh_dir/custom_task"
#!/bin/sh /etc/rc.common
# 设置启动优先级
START=99

boot() {
    # 重新添加缓存请求定时任务
    sed -i '/drop_caches/d' /etc/crontabs/root
    echo "15 3 * * * sync && echo 3 > /proc/sys/vm/drop_caches" >>/etc/crontabs/root

    # 删除现有的 wireguard_check 任务
    sed -i '/wireguard_check/d' /etc/crontabs/root

    # 获取 WireGuard 接口名称
    local wg_ifname=$(wg show | awk '/interface/ {print $2}')

    if [ -n "$wg_ifname" ]; then
        # 添加新的 wireguard_check 任务，每10分钟执行一次
        echo "*/10 * * * * /sbin/wireguard_check.sh" >>/etc/crontabs/root
        uci set system.@system[0].cronloglevel='9'
        uci commit system
        /etc/init.d/cron restart
    fi

    # 应用新的 crontab 配置
    crontab /etc/crontabs/root
}
EOF
    chmod +x "$sh_dir/custom_task"
}

add_wg_chk() {
    local sbin_path="$BUILD_DIR/package/base-files/files/sbin"
    if [[ -d "$sbin_path" ]]; then
        install -m 755 -D "$BASE_PATH/patches/wireguard_check.sh" "$sbin_path/wireguard_check.sh"
    fi
}




add_zn_m2_device() {
    # 目标仓库(lapeng668/immortalwrt)没有 zn_m2：构建时补 DTS/设备定义/板型固件
    local qdir="$BUILD_DIR/target/linux/qualcommax"
    [ -d "$qdir" ] || return 0
    [ -d "$BASE_PATH/patches/zn_m2" ] || return 0

    local dtsdir="$qdir/files/arch/arm64/boot/dts/qcom"
    mkdir -p "$dtsdir"
    \cp -f "$BASE_PATH/patches/zn_m2/ipq6000-m2.dts"      "$dtsdir/"
    \cp -f "$BASE_PATH/patches/zn_m2/ipq6000-cmiot.dtsi"  "$dtsdir/"
    \cp -f "$BASE_PATH/patches/zn_m2/ipq6018-common.dtsi" "$dtsdir/"

    local mk="$qdir/image/ipq60xx.mk"
    if ! grep -q 'define Device/zn_m2' "$mk"; then
        cat >> "$mk" <<'EOF'

define Device/zn_m2
	$(call Device/FitImage)
	$(call Device/UbiFit)
	DEVICE_VENDOR := ZN
	DEVICE_MODEL := M2
	BLOCKSIZE := 128k
	PAGESIZE := 2048
	SOC := ipq6000
	DEVICE_DTS_CONFIG := config@cp03-c1
	DEVICE_PACKAGES := ipq-wifi-zn_m2
endef
TARGET_DEVICES += zn_m2
EOF
    fi

    # 补齐 zn_m2 的 base-files 规则（WiFi caldata / 有线网口 / LED / sysupgrade）
    # 目标 immortalwrt 缺这些 zn,m2 规则：caldata 缺失→WiFi 起不来；网口不映射→有线无 IP
    python3 - "$BUILD_DIR/target/linux/qualcommax/ipq60xx/base-files" <<'PYEOF'
import sys, os
bf = sys.argv[1]
def insert_before(path, anchor, text, first_only=False):
    if not os.path.isfile(path):
        print("skip(missing):", path); return
    s = open(path).read()
    if 'zn,m2' in s:
        print("skip(exists):", path); return
    if anchor not in s:
        print("!! anchor NOT found:", path, repr(anchor)); return
    s = s.replace(anchor, text + anchor, 1) if first_only else s.replace(anchor, text + anchor)
    open(path,'w').write(s)
    print("patched:", os.path.relpath(path, bf))

insert_before(f"{bf}/etc/hotplug.d/firmware/11-ath11k-caldata", "\tnetgear,wax214)\n", "\tzn,m2|\\\n")
insert_before(f"{bf}/etc/board.d/02_network", "\tqihoo,360v6)\n", "\tzn,m2|\\\n", first_only=True)
insert_before(f"{bf}/etc/board.d/01_leds", "esac\n",
    'zn,m2)\n'
    '\tucidef_set_led_netdev "wan" "WAN" "blue:wan" "wan"\n'
    '\tucidef_set_led_netdev "wlan2g" "WLAN2G" "blue:wlan2g" "phy1-ap0"\n'
    '\tucidef_set_led_netdev "wlan5g" "WLAN5G" "blue:wlan5g" "phy0-ap0"\n'
    '\tucidef_set_led_netdev "lan" "LAN" "blue:lan" "br-lan"\n'
    '\t;;\n', first_only=True)
insert_before(f"{bf}/lib/upgrade/platform.sh", "\tqihoo,360v6)\n", "\tzn,m2|\\\n")
PYEOF
}

add_nn6000_device() {
    # 目标仓库(lapeng668/immortalwrt)没有 link_nn6000-v2：构建时补 DTS/设备定义/base-files 规则
    local qdir="$BUILD_DIR/target/linux/qualcommax"
    [ -d "$qdir" ] || return 0
    [ -d "$BASE_PATH/patches/nn6000" ] || return 0

    local dtsdir="$qdir/files/arch/arm64/boot/dts/qcom"
    mkdir -p "$dtsdir"
    \cp -f "$BASE_PATH/patches/nn6000/ipq6000-nn6000-v2.dts" "$dtsdir/"

    local mk="$qdir/image/ipq60xx.mk"
    if ! grep -q 'define Device/link_nn6000-v2' "$mk"; then
        cat >> "$mk" <<'EOF'

define Device/link_nn6000-v2
	$(call Device/FitImage)
	$(call Device/EmmcImage)
	DEVICE_VENDOR := Link
	DEVICE_MODEL := NN6000
	DEVICE_VARIANT := v2
	KERNEL_SIZE := 12288k
	SOC := ipq6000
	DEVICE_DTS_CONFIG := config@cp03-c1
	DEVICE_PACKAGES := ipq-wifi-link_nn6000
	IMAGE/factory.bin := append-kernel | pad-to $$(KERNEL_SIZE) | append-rootfs | append-metadata
endef
TARGET_DEVICES += link_nn6000-v2
EOF
    fi

    # eMMC 机型：caldata 从 0:ART 提取、四个 LAN + 一个 WAN、sysupgrade 按 BOOTCONFIG 选 A/B 槽
    python3 - "$qdir/ipq60xx/base-files" <<'PYEOF'
import sys, os
bf = sys.argv[1]
def patch(path, replacements):
    if not os.path.isfile(path):
        print("skip(missing):", path); return
    s = open(path).read()
    if 'link,nn6000-v2' in s:
        print("skip(exists):", path); return
    for old, new in replacements:
        if old not in s:
            print("!! anchor NOT found:", path, repr(old)); return
        s = s.replace(old, new, 1)
    open(path,'w').write(s)
    print("patched:", os.path.relpath(path, bf))

patch(f"{bf}/etc/hotplug.d/firmware/11-ath11k-caldata", [
    ("\tjdcloud,re-cs-02|\\\n", "\tlink,nn6000-v2|\\\n\tjdcloud,re-cs-02|\\\n"),
])

patch(f"{bf}/etc/board.d/02_network", [
    ("\tlinksys,mr7350|\\\n", "\tlink,nn6000-v2|\\\n\tlinksys,mr7350|\\\n"),
])

upgrade_old = (
    "\tjdcloud,re-ss-01|\\\n"
    "\tjdcloud,re-cs-02|\\\n"
    "\tjdcloud,re-cs-07)\n"
    "\t\tCI_KERNPART=\"0:HLOS\"\n"
)
upgrade_new = (
    "\tlink,nn6000-v2)\n"
    "\t\tlocal cfgpart=$(find_mmc_part \"0:BOOTCONFIG\")\n"
    "\t\tpart_num=\"$(hexdump -e '1/1 \"%01x|\"' -n 1 -s 148 -C $cfgpart | cut -f 1 -d \"|\" | head -n1)\"\n"
    "\t\tif [ \"$part_num\" -eq \"1\" ]; then\n"
    "\t\t\tCI_KERNPART=\"0:HLOS_1\"\n"
    "\t\t\tCI_ROOTPART=\"rootfs_1\"\n"
    "\t\telse\n"
    "\t\t\tCI_KERNPART=\"0:HLOS\"\n"
    "\t\t\tCI_ROOTPART=\"rootfs\"\n"
    "\t\tfi\n"
    "\t\temmc_do_upgrade \"$1\"\n"
    "\t\t;;\n"
) + upgrade_old

copy_old = (
    "\tjdcloud,re-ss-01|\\\n"
    "\tjdcloud,re-cs-02|\\\n"
    "\tjdcloud,re-cs-07)\n"
    "\t\temmc_copy_config\n"
)
copy_new = (
    "\tlink,nn6000-v2|\\\n"
) + copy_old

patch(f"{bf}/lib/upgrade/platform.sh", [
    (upgrade_old, upgrade_new),
    (copy_old, copy_new),
])
PYEOF
}

add_local_ipq_wifi_packages() {
    # 目标仓库的 ipq-wifi 不包含这两块板子的 BDF，且多设备构建需要按设备安装，
    # 因此本地生成 ipq-wifi-zn_m2 / ipq-wifi-link_nn6000 包（每台设备的 rootfs 各装各的 board-2.bin）
    local pkgroot="$BUILD_DIR/package"
    [ -d "$pkgroot" ] || return 0

    make_bdf_pkg() {
        local name=$1 title=$2 src=$3
        local dst="$pkgroot/$name"
        [ -f "$src" ] || return 0
        [ -f "$dst/Makefile" ] && return 0
        mkdir -p "$dst/files"
        \cp -f "$src" "$dst/files/board-2.bin"
        cat > "$dst/Makefile" <<EOF
include \$(TOPDIR)/rules.mk

PKG_NAME:=$name
PKG_VERSION:=1
PKG_RELEASE:=1

include \$(INCLUDE_DIR)/package.mk

define Package/$name
  SECTION:=firmware
  CATEGORY:=Firmware
  TITLE:=board-2.bin for $title
endef

define Build/Compile
endef

define Package/$name/install
	\$(INSTALL_DIR) \$(1)/lib/firmware/ath11k/IPQ6018/hw1.0
	\$(INSTALL_DATA) \$(CURDIR)/files/board-2.bin \$(1)/lib/firmware/ath11k/IPQ6018/hw1.0/board-2.bin
endef

\$(eval \$(call BuildPackage,$name))
EOF
    }

    make_bdf_pkg "ipq-wifi-zn_m2" "ZN M2" "$BASE_PATH/patches/zn_m2/board-zn_m2.ipq6018"
    make_bdf_pkg "ipq-wifi-link_nn6000" "Link NN6000" "$BASE_PATH/patches/nn6000/board-link_nn6000.ipq6018"
}

fix_unblockneteasemusic() {
    # small8 的包会把程序装进空的嵌套目录；0.29.0 的独立 bundle 位于 precompiled/
    local makefile="$BUILD_DIR/feeds/small8/UnblockNeteaseMusic/Makefile"
    [ -f "$makefile" ] || return 0
    python3 - "$makefile" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
replacements = [
    (
        "\ttar -xzvf $(DL_DIR)/$(PKG_SOURCE) -C $(PKG_BUILD_DIR)\n"
        "\tmkdir -p $(PKG_BUILD_DIR)/$(PKG_NAME)\n"
        "\techo -e $(PKG_VERSION) > $(PKG_BUILD_DIR)/$(PKG_NAME)/core_ver",
        "\ttar -xzf $(DL_DIR)/$(PKG_SOURCE) --strip-components=1 -C $(PKG_BUILD_DIR)\n"
        "\techo -e $(PKG_VERSION) > $(PKG_BUILD_DIR)/core_ver",
    ),
    (
        "\t$(CP) $(PKG_BUILD_DIR)/$(PKG_NAME)/* $(1)/usr/share/$(PKG_NAME)",
        "\t$(CP) $(PKG_BUILD_DIR)/precompiled/* $(1)/usr/share/$(PKG_NAME)/\n"
        "\t$(INSTALL_DATA) $(PKG_BUILD_DIR)/ca.crt $(PKG_BUILD_DIR)/server.crt \\\n"
        "\t\t$(PKG_BUILD_DIR)/server.key $(PKG_BUILD_DIR)/package.json \\\n"
        "\t\t$(PKG_BUILD_DIR)/core_ver $(1)/usr/share/$(PKG_NAME)/",
    ),
]
for old, new in replacements:
    if old in text:
        text = text.replace(old, new, 1)
    elif new not in text:
        raise SystemExit(f"UnblockNeteaseMusic Makefile 未匹配到待修复内容: {old!r}")
path.write_text(text)
PY
}

fix_unblockmusic_init_env() {
    # 0.29.0 的独立 bundle 把证书路径写死为 __dirname/../server.{key,crt}，
    # 而证书与 app.js 同装在 /usr/share/UnblockNeteaseMusic/，bundle 默认找不到证书，
    # 一启动就崩溃 -> procd 反复重启。bundle 支持 SIGN_KEY/SIGN_CERT 覆盖，
    # 在启动 node 前导出，让两个 node 进程（http/https）都能定位证书。
    local init="$BUILD_DIR/feeds/small8/luci-app-unblockmusic/root/etc/init.d/unblockmusic"
    [ -f "$init" ] || return 0
    python3 - "$init" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
old = (
    "            export ENABLE_LOCAL_VIP=true\n"
    "        fi\n"
    "        node /usr/share/UnblockNeteaseMusic/app.js -p 5200 $musictype >>/tmp/unblockmusic.log 2>&1 &"
)
new = (
    "            export ENABLE_LOCAL_VIP=true\n"
    "        fi\n"
    "        export SIGN_KEY=/usr/share/UnblockNeteaseMusic/server.key\n"
    "        export SIGN_CERT=/usr/share/UnblockNeteaseMusic/server.crt\n"
    "        node /usr/share/UnblockNeteaseMusic/app.js -p 5200 $musictype >>/tmp/unblockmusic.log 2>&1 &"
)
if old in text:
    text = text.replace(old, new, 1)
elif new not in text:
    raise SystemExit("unblockmusic init 脚本未匹配到 nodejs 启动块，无法注入证书环境变量")
path.write_text(text)
PY
}

add_boost_system_stub() {
    # Boost 1.90 移除了 boost-system，small8 的 trojan-plus 仍依赖它，补一个空壳包
    local dst="$BUILD_DIR/package/boost-system"
    [ -d "$BASE_PATH/patches/boost-system" ] || return 0
    [ -d "$BUILD_DIR/package" ] || return 0
    if [ ! -f "$dst/Makefile" ]; then
        mkdir -p "$dst/files"
        \cp -f "$BASE_PATH/patches/boost-system/Makefile" "$dst/"
        \cp -f "$BASE_PATH/patches/boost-system/files/README" "$dst/files/"
    fi
}

add_nf_conntrack6_stub() {
    # Linux 5.0+ 把 IPv6 conntrack 并入 nf_conntrack，OpenWrt 已无 kmod-nf-conntrack6 包，
    # 但 small8/firewall、jool、openvswitch 仍依赖它，导致安装 dockerd（依赖 uci-firewall）时失败。
    # 补一个空壳包，依赖 kmod-nf-conntrack，让依赖名可解析。
    local dst="$BUILD_DIR/package/nf-conntrack6"
    [ -d "$BASE_PATH/patches/nf-conntrack6" ] || return 0
    [ -d "$BUILD_DIR/package" ] || return 0
    if [ ! -f "$dst/Makefile" ]; then
        mkdir -p "$dst/files"
        \cp -f "$BASE_PATH/patches/nf-conntrack6/Makefile" "$dst/"
        \cp -f "$BASE_PATH/patches/nf-conntrack6/files/README" "$dst/files/"
    fi
}

main() {
    clone_repo
    clean_up
    reset_feeds_conf
    # ZWRT/ZXWRT 已固定官方 feeds，避免通用 small8/qmodem 和软件包补丁污染目标源码
    if [[ $REPO_URL == *ZWRT* || $REPO_URL == *ZXWRT* ]]; then
        ./scripts/feeds clean
        ./scripts/feeds update -a
        ./scripts/feeds install -a
        # 上游机型 profile 的 DEVICE_PACKAGES 默认强制带 Design 主题，这里从源码中移除
        for mk in target/linux/zte/image/pon-onus.mk target/linux/zte/image/routers.mk; do
            if [[ -f $mk ]]; then
                sed -i 's/[[:space:]]*luci-theme-design[[:space:]]*/ /' "$mk"
            fi
        done
        # istore 相关包以本地包形式注入，避免 small8 feed 直接安装时的 kconfig 依赖问题
        local small8_dir="$BASE_PATH/.small8-istore"
        if [[ ! -d $small8_dir ]]; then
            git clone --depth 1 --filter=blob:none --sparse https://github.com/kenzok8/small-package.git "$small8_dir"
            git -C "$small8_dir" sparse-checkout set taskd luci-lib-taskd luci-lib-xterm quickstart luci-app-quickstart luci-app-store luci-app-istorex
        fi
        mkdir -p package/istore
        for pkg in taskd luci-lib-taskd luci-lib-xterm quickstart luci-app-quickstart luci-app-store luci-app-istorex; do
            rm -rf "package/istore/$pkg"
            cp -a "$small8_dir/$pkg" "package/istore/$pkg"
        done
        rm -f package/istore/luci-app-store/Makefile.rej
        # taskd 只是 procd 脚本，script-utils/coreutils 依赖在 ZWRT 中不可用，收敛到 +procd
        sed -i 's/^[[:space:]]*DEPENDS:=.*/\tDEPENDS:=+procd/' package/istore/taskd/Makefile
        return
    fi
    update_feeds
    remove_unwanted_packages
   # fix_default_set
    fix_miniupmpd
    update_golang
   # change_dnsmasq2full
   # chk_fullconenat
   # fix_mk_def_depends
   # add_wifi_default_set
   # update_default_lan_addr
   # remove_something_nss_kmod
   # remove_affinity_script
    fix_build_for_openssl
#    update_ath11k_fw
    fix_mkpkg_format_invalid
    fix_unblockneteasemusic
    fix_unblockmusic_init_env
    chanage_cpuusage
   # update_tcping
    add_wg_chk
    set_custom_task
   # update_pw_ha_chk
   # install_opkg_distfeeds
   # update_nss_pbuf_performance
    if [[ $REPO_URL != *rtl9617c-immortalwrt* ]]; then
        add_ax6600_led
        add_zn_m2_device
        add_nn6000_device
        add_local_ipq_wifi_packages
    fi
    add_boost_system_stub
    add_nf_conntrack6_stub
    install_feeds
}

main "$@"
