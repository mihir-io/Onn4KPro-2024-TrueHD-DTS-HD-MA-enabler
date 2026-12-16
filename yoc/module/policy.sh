# Shared by the installer and boot scripts.
POLICY_LINK=/odm/etc/audio_policy_configuration.xml
POLICY=/oem/etc/audio_policy_configuration.xml
HDMI_CAP=/sys/class/amhdmitx/amhdmitx0/aud_cap
MODULE_ID=onn-truehd-sna
MODULES_DIR=/data/adb/modules
MODULES_UPDATE_DIR=/data/adb/modules_update

STOCK_SHA=a51d17beacf9ba7b6606d0a1ea6765b1b3c43aa3e22fe1056e09eb86c4b50619
PATCH_SHA=b12bc4c62444773ce9bceae7f2a852cc8302ec9c06435579422b37ebc64c3489
LEGACY_SHA=8fddafd8ed13be743cd23735d776cee761cf5b910a99591f4fe5b45619e52b15
FINGERPRINT=onn/onn_4k_gtv/YOC:14/URO4.260304.092/16202347:user/release-keys

supported_device() {
    [ "$(getprop ro.product.device)" = YOC ] &&
        [ "$(getprop ro.soc.model)" = AMLS905Y4 ] &&
        [ "$(getprop ro.product.name)" = onn_4k_gtv ]
}

supported_firmware() {
    [ "$(getprop ro.build.fingerprint)" = "$FINGERPRINT" ] &&
        [ "$(getprop ro.vendor.build.fingerprint)" = "$FINGERPRINT" ] &&
        [ "$(readlink -f "$POLICY_LINK")" = "$POLICY" ]
}

policy_hash() {
    local sum
    sum=$(sha256sum "$1") || return 1
    printf '%s\n' "${sum%% *}"
}

patch_policy() {
    # Preserve the original offload paths for non-HDMI routes.
    # Let the dynamic HDMI ports handle enabled Dolby formats.
    awk '
        {
            if (/<mixPort name="(compress offload|tunnel compress offload)"/) {
                hdmi = $0
                sub(/mixPort name="/, "mixPort name=\"hdmi ", hdmi)
            } else if (hdmi != "") {
                if (/<profile name="(ac3|eac3|eac3-joc) raw"/) dolby = 1
                if (!dolby) hdmi = hdmi "\n" $0
                if (/\/>$/) dolby = 0
                if (/<\/mixPort>/) {
                    print
                    print hdmi
                    hdmi = ""
                    next
                }
            }
            sub(/mmap_no_irq_out_dynamic,compress offload,tunnel compress offload,/, "mmap_no_irq_out_dynamic,hdmi compress offload,hdmi tunnel compress offload,")
            if (/<devicePort tagName="HDMI Out"/) {
                sub(/ encodedFormats="AUDIO_FORMAT_DTS_HD( AUDIO_FORMAT_DOLBY_TRUEHD)?"/, "")
            }
            if (/<profile name="dtshd raw"/) skip_profile = 1
            if (skip_profile) {
                if (/\/>$/) skip_profile = 0
                next
            }
            if (/<format name="AUDIO_FORMAT_(DTS_HD|DOLBY_TRUEHD)" \/>$/) next
        }
        { print }
        /<format name="AUDIO_FORMAT_DTS" \/>$/ {
            print "            <format name=\"AUDIO_FORMAT_DTS_HD\" />"
            print "            <format name=\"AUDIO_FORMAT_DOLBY_TRUEHD\" />"
        }
    ' "${1:-$POLICY}"
}

# The Dolby codec otherwise decodes 5.1 DD+ to stereo even when Android
# allows multichannel PCM. 255 selects the vendor decoder's six-channel
# ceiling. Read the physical HDMI capability once at audio initialization.
configure_dolby_pcm() {
    grep -Eq '^PCM, +[678] ch,' "$HDMI_CAP" 2>/dev/null || return 0
    [ -z "$(getprop vendor.media.udc.output_ch)" ] || return 0
    setprop vendor.media.udc.output_ch 255
}
