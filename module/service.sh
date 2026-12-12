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

if ! supported_device || ! supported_firmware ||
        [ "$(policy_hash "$POLICY")" != "$STOCK_SHA" ] ||
        [ "$(policy_hash "$PATCHED")" != "$PATCH_SHA" ]; then
    log_status "Skipping audio changes because the installed firmware or policy differs"
    exit 0
fi

while module_enabled && [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 3; done
module_enabled || exit 0
for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    set_bypass && break
    sleep 1
done

# Apply the DTS-HD profile when the HDMI sink advertises the codec and no
# player is active. This also handles a receiver that powers on after the onn.
while module_enabled; do
    if grep -q '^DTS-HD,' "$HDMI_CAP" 2>/dev/null; then
        sessions=$(dumpsys -t 3 media_session 2>/dev/null)
        if [ -n "$sessions" ] && ! printf '%s\n' "$sessions" | grep -q 'PlaybackState {state=PLAYING'; then
            break
        fi
    fi
    sleep 3
done
module_enabled || exit 0

if [ "$(policy_hash "$POLICY")" != "$STOCK_SHA" ]; then
    log_status "Another overlay changed the audio policy before DTS-HD could be applied"
    exit 0
fi

previous_pid=$(pidof audioserver)
if ! chcon u:object_r:vendor_configs_file:s0 "$PATCHED" || ! mount -o bind "$PATCHED" "$POLICY"; then
    log_status "Unable to mount the DTS-HD audio policy"
    exit 1
fi

if setprop ctl.restart audioserver; then
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
        sleep 1
        current_pid=$(pidof audioserver)
        if [ -n "$current_pid" ] && [ "$current_pid" != "$previous_pid" ] &&
                [ "$(service check media.audio_policy)" = 'Service media.audio_policy: found' ] &&
                set_bypass; then
            log_status "DTS-HD audio policy mounted and HDMI BYPASS restored"
            exit 0
        fi
    done
fi

log_status "Audio restart or HDMI BYPASS failed; restoring the stock audio policy"
if umount "$POLICY"; then
    setprop ctl.restart audioserver
fi
exit 1
