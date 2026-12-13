#!/system/bin/sh
MODDIR=${0%/*}
if [ "${1:-}" != global ]; then
    exec su -M -c "sh '$MODDIR/service.sh' global"
fi

. "$MODDIR/policy.sh"
PATCHED=$MODDIR/audio_policy_configuration.xml

log_status() {
    log -t onn-truehd-sna "$*"
}

module_enabled() {
    [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ]
}

set_bypass() {
    state=$(CLASSPATH="$MODDIR/setparam.dex" app_process / SetParam hdmi_format=6 2>/dev/null)
    case "$state" in
        *'digital_output_format=bypass'*) return 0 ;;
    esac
    return 1
}

receiver_ready() {
    grep -q '^DTS-HD,' "$HDMI_CAP" 2>/dev/null || return 1
    [ "$DEVICE" = SNA ] || grep -q '^MAT,' "$HDMI_CAP" 2>/dev/null
}

if ! supported_device || ! supported_firmware ||
        [ "$(policy_hash "$POLICY")" != "$STOCK_SHA" ] ||
        [ "$(policy_hash "$PATCHED")" != "$PATCH_SHA" ]; then
    log_status "Skipping audio changes because the installed firmware or policy differs"
    exit 0
fi

while module_enabled && [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 3; done
module_enabled || exit 0
if [ "$DEVICE" = SNA ]; then
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
        set_bypass && break
        sleep 1
    done
fi

# Wait for the receiver and for playback to stop before restarting audio.
while module_enabled; do
    if receiver_ready; then
        sessions=$(dumpsys -t 3 media_session 2>/dev/null)
        if [ -n "$sessions" ] && ! printf '%s\n' "$sessions" | grep -q 'PlaybackState {state=PLAYING'; then
            break
        fi
    fi
    sleep 3
done
module_enabled || exit 0

if [ "$(policy_hash "$POLICY")" != "$STOCK_SHA" ]; then
    log_status "Another overlay changed the audio policy before the HDMI formats could be applied"
    exit 0
fi

previous_pid=$(pidof audioserver)
if ! chcon u:object_r:vendor_configs_file:s0 "$PATCHED" || ! mount -o bind "$PATCHED" "$POLICY"; then
    log_status "Unable to mount the HDMI audio policy"
    exit 1
fi

if setprop ctl.restart audioserver; then
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
        sleep 1
        current_pid=$(pidof audioserver)
        if [ -n "$current_pid" ] && [ "$current_pid" != "$previous_pid" ] &&
                [ "$(service check media.audio_policy)" = 'Service media.audio_policy: found' ] &&
                set_bypass; then
            log_status "HDMI audio policy mounted for $DEVICE and BYPASS restored"
            exit 0
        fi
    done
fi

log_status "Audio restart or HDMI BYPASS failed; restoring the stock audio policy"
if umount "$POLICY"; then
    setprop ctl.restart audioserver
fi
exit 1
