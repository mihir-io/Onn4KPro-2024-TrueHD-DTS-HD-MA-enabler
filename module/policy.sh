# Shared by the installer and boot scripts.
POLICY_LINK=/odm/etc/audio_policy_configuration.xml
POLICY=/oem/etc/audio_policy_configuration.xml
FINGERPRINT=onn/jarvis/SNA:14/URO4.260304.092/16202347:user/release-keys
STOCK_SHA=c76a0156c8f0fe518dc40f6faf949ae1c96774a24fcf43dbd181871ddb2ef295
PATCH_SHA=83bbbaa730e8534a03984588de37d326b8eb1d6120ec196e57b045bf789d74fc
HDMI_CAP=/sys/class/amhdmitx/amhdmitx0/aud_cap
MODULES_DIR=/data/adb/modules
MODULES_UPDATE_DIR=/data/adb/modules_update
LEGACY_ID=onn-plex-dtshd-sna

supported_device() {
    [ "$(getprop ro.product.device)" = SNA ] &&
        [ "$(getprop ro.soc.model)" = AMLS905X4 ]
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
