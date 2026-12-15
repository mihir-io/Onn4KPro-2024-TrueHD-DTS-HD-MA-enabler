# Shared by the installer and boot scripts.
POLICY_LINK=/odm/etc/audio_policy_configuration.xml
POLICY=/oem/etc/audio_policy_configuration.xml
HDMI_CAP=/sys/class/amhdmitx/amhdmitx0/aud_cap
MODULE_ID=onn-truehd-sna
MODULES_DIR=/data/adb/modules
MODULES_UPDATE_DIR=/data/adb/modules_update

supported_device() {
    DEVICE=$(getprop ro.product.device)
    case "$DEVICE" in
        SNA)
            [ "$(getprop ro.soc.model)" = AMLS905X4 ] || return 1
            FINGERPRINT=onn/jarvis/SNA:14/URO4.260304.092/16202347:user/release-keys
            STOCK_SHA=c76a0156c8f0fe518dc40f6faf949ae1c96774a24fcf43dbd181871ddb2ef295
            PREVIOUS_PATCH_SHA=83bbbaa730e8534a03984588de37d326b8eb1d6120ec196e57b045bf789d74fc
            PATCH_SHA=7177c7fb4ec50c6aa9cfd196fc7d2995009230c79edb95803661d1c92a7c60c7
            LEGACY_ID=onn-plex-dtshd-sna
            ;;
        YOC)
            [ "$(getprop ro.soc.model)" = AMLS905Y4 ] || return 1
            FINGERPRINT=onn/onn_4k_gtv/YOC:14/URO4.260304.092/16202347:user/release-keys
            STOCK_SHA=a51d17beacf9ba7b6606d0a1ea6765b1b3c43aa3e22fe1056e09eb86c4b50619
            PATCH_SHA=8fddafd8ed13be743cd23735d776cee761cf5b910a99591f4fe5b45619e52b15
            LEGACY_ID=
            ;;
        *) return 1 ;;
    esac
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
    awk -v device="$DEVICE" -v upgrade="${2:-0}" '
        device == "SNA" && /<devicePort tagName="HDMI Out" type="AUDIO_DEVICE_OUT_AUX_DIGITAL" role="sink"( encodedFormats="AUDIO_FORMAT_DTS_HD")?>$/ {
            sub(/( encodedFormats="AUDIO_FORMAT_DTS_HD")?>$/, " encodedFormats=\"AUDIO_FORMAT_DTS_HD AUDIO_FORMAT_DOLBY_TRUEHD\">")
        }
        device == "YOC" && /<devicePort tagName="HDMI Out" type="AUDIO_DEVICE_OUT_AUX_DIGITAL" role="sink" \/>$/ {
            sub(/ \/>$/, " encodedFormats=\"AUDIO_FORMAT_DTS_HD AUDIO_FORMAT_DOLBY_TRUEHD\" />")
        }
        { print }
        !upgrade && /<mixPort name="direct output" role="source" flags="AUDIO_OUTPUT_FLAG_DIRECT">$/ {
            direct = 1
            next
        }
        direct {
            if ($0 ~ /<profile name="" ?\/>$/) {
                end = device == "YOC" ? " />" : "/>"
                print "                    <profile name=\"dtshd raw\" format=\"AUDIO_FORMAT_DTS_HD\""
                print "                             samplingRates=\"48000 96000 192000\""
                print "                             channelMasks=\"AUDIO_CHANNEL_OUT_5POINT1 AUDIO_CHANNEL_OUT_7POINT1\"" end
            }
            direct = 0
        }
        !upgrade && /<format name="AUDIO_FORMAT_DTS" \/>$/ {
            print "            <format name=\"AUDIO_FORMAT_DTS_HD\" />"
            print "            <format name=\"AUDIO_FORMAT_DOLBY_TRUEHD\" />"
        }
        upgrade && /<format name="AUDIO_FORMAT_DTS_HD" \/>$/ {
            print "            <format name=\"AUDIO_FORMAT_DOLBY_TRUEHD\" />"
        }
    ' "${1:-$POLICY}"
}
