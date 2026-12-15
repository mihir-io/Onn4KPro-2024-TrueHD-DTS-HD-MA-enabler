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
            PATCH_SHA=3e50378e48e15afee3597f498f0f3f9744561219add48ba55fabdc964cdcff52
            V250_PATCH_SHA=4fc9e167477578169526b919b26b7c8f020890fc706e4bdd915a1fd7af34dda0
            STATIC_PATCH_SHA=7177c7fb4ec50c6aa9cfd196fc7d2995009230c79edb95803661d1c92a7c60c7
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
    # SNA resolves HDMI profiles at connection time. Static encodedFormats
    # would force support into the settings UI, and fixed direct profiles
    # would survive the Android manual surround filter. Strip both on upgrade.
    awk -v device="$DEVICE" '
        device == "SNA" {
            # Separate the HDMI copies of the three ports with fixed Dolby
            # profiles. The dynamic direct paths already advertise enabled
            # AC-3, E-AC-3 and JOC. Preserve AC-4, AAC and IEC offload, and
            # keep the original ports intact for all non-HDMI outputs.
            if (/<mixPort name="(ms12 direct|compress offload|tunnel compress offload)"/) {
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
            sub(/mmap_no_irq_out_dynamic,ms12 direct,compress offload,tunnel compress offload,/, "mmap_no_irq_out_dynamic,hdmi ms12 direct,hdmi compress offload,hdmi tunnel compress offload,")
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
        device == "YOC" && /<devicePort tagName="HDMI Out" type="AUDIO_DEVICE_OUT_AUX_DIGITAL" role="sink" \/>$/ {
            sub(/ \/>$/, " encodedFormats=\"AUDIO_FORMAT_DTS_HD AUDIO_FORMAT_DOLBY_TRUEHD\" />")
        }
        { print }
        device == "YOC" && /<mixPort name="direct output" role="source" flags="AUDIO_OUTPUT_FLAG_DIRECT">$/ {
            direct = 1
            next
        }
        direct {
            if ($0 ~ /<profile name="" ?\/>$/) {
                print "                    <profile name=\"dtshd raw\" format=\"AUDIO_FORMAT_DTS_HD\""
                print "                             samplingRates=\"48000 96000 192000\""
                print "                             channelMasks=\"AUDIO_CHANNEL_OUT_5POINT1 AUDIO_CHANNEL_OUT_7POINT1\" />"
            }
            direct = 0
        }
        /<format name="AUDIO_FORMAT_DTS" \/>$/ {
            print "            <format name=\"AUDIO_FORMAT_DTS_HD\" />"
            print "            <format name=\"AUDIO_FORMAT_DOLBY_TRUEHD\" />"
        }
    ' "${1:-$POLICY}"
}

# SNA's Dolby codec otherwise decodes 5.1 DD+ to stereo even when Android
# allows multichannel PCM. 255 selects the vendor decoder's six-channel
# ceiling. Read the physical HDMI capability once at audio initialization.
configure_dolby_pcm() {
    [ "$DEVICE" = SNA ] || return 0
    grep -Eq '^PCM, +[678] ch,' "$HDMI_CAP" 2>/dev/null || return 0
    [ -z "$(getprop vendor.media.udc.output_ch)" ] || return 0
    setprop vendor.media.udc.output_ch 255
}
