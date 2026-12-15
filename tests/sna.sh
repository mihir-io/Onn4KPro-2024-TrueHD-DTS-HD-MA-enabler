#!/bin/sh
# Use local copies of the SNA firmware files. No device writes are needed.
set -eu
if [ "$#" -ne 1 ]; then
    echo "Usage: $0 DIR_WITH_STOCK_SNA_FILES" >&2
    exit 2
fi
stock=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
. module/policy.sh
. module/native_auto.sh
. module/dts_hd.sh
getprop() {
    case "$1" in
        ro.product.device) echo SNA ;;
        ro.soc.model) echo AMLS905X4 ;;
        *) return 1 ;;
    esac
}
supported_device
work=$(mktemp -d "${TMPDIR:-/tmp}/onn-sna.XXXXXXXX")
trap 'rm -f "$work/policy.xml" "$work/truehd.so" "$work/final.so" "$work/final.so.v241" "$work/final.so.v250" "$work/aud_cap" "$work/decoder.so"; rmdir "$work"' EXIT
check_policy() {
    patch_policy "$1" > "$work/policy.xml"
    [ "$(policy_hash "$work/policy.xml")" = "$PATCH_SHA" ]
    grep -q 'format name="AUDIO_FORMAT_DTS_HD"' "$work/policy.xml"
    grep -q 'format name="AUDIO_FORMAT_DOLBY_TRUEHD"' "$work/policy.xml"
    if grep -Eq 'profile name="dtshd raw"|HDMI Out.*encodedFormats=.*DTS_HD' "$work/policy.xml"; then
        echo "Static DTS-HD advertisement in SNA policy" >&2
        exit 1
    fi
}
[ "$(policy_hash "$stock/audio_policy_configuration.xml")" = "$STOCK_SHA" ]
check_policy "$stock/audio_policy_configuration.xml"
patch_jarvis_hal "$stock/audio.primary.amlogic.so" "$work/truehd.so"
add_jarvis_dts_hd_to_hal "$work/truehd.so" "$work/final.so"
patch_jarvis_dts_decoder "$stock/libamladecs.so" "$work/decoder.so"
echo "Verified stock SNA policy, HAL and DTS packetizer"

# Optionally check copies of earlier Magisk overlays as upgrade inputs.
if [ -e "$stock/legacy.xml" ]; then
    [ "$(policy_hash "$stock/legacy.xml")" = "$PREVIOUS_PATCH_SHA" ]
    check_policy "$stock/legacy.xml"
    echo "Verified legacy SNA policy upgrade"
fi
if [ -e "$stock/v241.xml" ]; then
    [ "$(policy_hash "$stock/v241.xml")" = "$STATIC_PATCH_SHA" ]
    check_policy "$stock/v241.xml"
    echo "Verified static SNA policy upgrade"
fi
if [ -e "$stock/v241.so" ]; then
    add_jarvis_hdmi_profiles "$stock/v241.so" "$work/final.so"
    echo "Verified v2.4.1 HAL upgrade"
fi

if [ -e "$stock/v250.xml" ]; then
    [ "$(policy_hash "$stock/v250.xml")" = "$V250_PATCH_SHA" ]
    check_policy "$stock/v250.xml"
    echo "Verified v2.5.0 HDMI policy upgrade"
fi
if [ -e "$stock/v250.so" ]; then
    add_jarvis_multichannel_pcm "$stock/v250.so" "$work/final.so"
    echo "Verified v2.5.0 HAL upgrade"
fi

HDMI_CAP="$work/aud_cap"
getprop() { echo "$existing"; }
setprop() { change="$1=$2"; }
test_decoder() {
    DEVICE=$1
    existing=$2
    change=
    echo "$3" > "$HDMI_CAP"
    configure_dolby_pcm
    [ "$change" = "$4" ]
}
expected=vendor.media.udc.output_ch=255
test_decoder SNA "" "PCM, 8 ch, 48 kHz" "$expected"
test_decoder SNA "" "PCM, 6 ch, 48 kHz" "$expected"
test_decoder SNA "" "PCM, 2 ch, 48 kHz" ""
test_decoder SNA "" "Dolby_Digital+, 8 ch, 48 kHz" ""
test_decoder SNA "" "" ""
test_decoder SNA 2 "PCM, 8 ch, 48 kHz" ""
test_decoder YOC "" "PCM, 8 ch, 48 kHz" ""
echo "Verified decoder capability and existing setting checks"
