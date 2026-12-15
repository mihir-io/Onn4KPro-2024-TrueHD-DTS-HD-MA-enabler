# Verified vendor library for the SNA URO4.260304.092 build only.
HAL_LIBRARY=/vendor/lib/hw/audio.primary.amlogic.so
HAL_STOCK_SHA=478ae2a86d1a224f4ae3652f72fd3f0fc15ac6b1a62f8ea32c63e79114e7b44d
HAL_AUTO_SHA=1a2102a3ec9fa92895341b5e2631c6698568bb34a0f0b3a225da1621e531699b

write_hal_u32() {
    local output="$1" offset="$2" value="$3" bytes
    bytes=$(printf '\\0%03o\\0%03o\\0%03o\\0%03o' \
        "$((value & 255))" "$(((value >> 8) & 255))" \
        "$(((value >> 16) & 255))" "$(((value >> 24) & 255))")
    printf '%b' "$bytes" | dd of="$output" bs=1 seek="$((offset))" conv=notrunc 2>/dev/null
}

patch_jarvis_hal() {
    local input="$1" output="$2" insert=$((0x11eaf0)) offset value
    [ "$(policy_hash "$input")" = "$HAL_STOCK_SHA" ] || return 1

    # Insert a page at the end of the executable PT_LOAD. The 52-byte
    # Thumb stub preserves the stock BYPASS branch and additionally admits
    # AUTO (5) only for raw TrueHD, HDMI-only routing, and the existing
    # TrueHD/MAT sink eligibility check. Other cases return to the stock
    # fallback. The rest of the inserted page preserves load alignment.
    {
        head -c "$insert" "$input" &&
        printf '%s' 'BigV0AUoEdEBLg/RuvEBDwzR1fjcErH1gG8H0dX4ZBOx8WBvBNCx8RBfAdCQ9+m8kPevvA==' | base64 -d &&
        dd if=/dev/zero bs=1 count=$((4096 - 52)) 2>/dev/null &&
        tail -c "+$((insert + 1))" "$input"
    } > "$output" || return 1

    # Replace cmp/bne in is_ms12_passthrough with a branch to the stub.
    printf '%s' 'b/A3uw==' | base64 -d |
        dd of="$output" bs=1 seek=$((0xaf47e)) conv=notrunc 2>/dev/null || return 1

    # Extend the executable segment by the stub size and shift the later
    # file offsets by one page. All original virtual addresses are retained.
    while read -r offset value; do
        write_hal_u32 "$output" "$offset" "$value" || return 1
    done <<'HEADERS'
0x20 0x128324
0x84 0xb5004
0x88 0xb5004
0x98 0x11faf0
0xb8 0x122240
0xd8 0x120274
0xf8 0x11faf0
0x1285b4 0x11faf0
0x1285dc 0x120258
0x128604 0x120260
0x12862c 0x120274
0x128654 0x12041c
0x12867c 0x120a94
0x1286a4 0x122240
0x1286cc 0x123054
0x1286f4 0x123054
0x12871c 0x1230a2
0x128744 0x1231b0
HEADERS
    [ "$(policy_hash "$output")" = "$HAL_AUTO_SHA" ]
}
