# Build R29

Triggers a CI rebuild against `happyhappytwo/openwrt-66.x` branch
`kernel-6.6.163-upgrade` at commit `deafd31`.

## Changes since r28 (which failed at ecm_ipv4.c)

- Added `0604-6-bridge-vlan-offload-helpers.patch`, providing three kernel
  symbols required by `qca-nss-ecm` under `ECM_BRIDGE_VLAN_FILTERING_ENABLE=y`:
  - `br_fdb_find_vid_by_mac`
  - `br_dev_is_vlan_filter_enabled`
  - `br_vlan_update_stats`
- Extracted from the upstream QCA patch (`coolsnowwolf/lede` 0606-1 for 6.6)
  and trimmed to only the three missing symbols to avoid conflicting with the
  existing CORE `br_port_dev_get` implementation.

## Local verification

- Patch applies cleanly on stock Linux 6.6.163 source (zero fuzz).
- Patch applies cleanly on top of the CORE / bridge-mgr / mcs patches that also
  touch `include/linux/if_bridge.h` (offset 3, no conflicts).
- Header structure verified: extern declarations inside the
  `CONFIG_BRIDGE_VLAN_FILTERING` block, static-inline stubs in the `#else`
  branch, functions exported with `EXPORT_SYMBOL_GPL` in `net/bridge/br_vlan.c`.
