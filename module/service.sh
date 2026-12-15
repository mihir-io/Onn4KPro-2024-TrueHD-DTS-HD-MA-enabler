#!/system/bin/sh
MODDIR=${0%/*}
if [ "${1:-}" != global ]; then
    exec su -M -c "sh '$MODDIR/service.sh' global"
fi

. "$MODDIR/policy.sh"
. "$MODDIR/native_auto.sh"
. "$MODDIR/dts_hd.sh"
PATCHED=$MODDIR/audio_policy_configuration.xml
PATCHED_HAL=$MODDIR/audio.primary.amlogic.so
PATCHED_DECODER=$MODDIR/libamladecs.so

log_status() {
    log -t onn-truehd-sna "$*"
}

module_enabled() {
    [ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ]
}

set_bypass() {
    # Android's Never use surround setting explicitly requests PCM.
    [ "$(settings get global encoded_surround_output)" != 1 ] || return 0
    state=$(CLASSPATH="$MODDIR/setparam.dex" app_process / SetParam hdmi_format=6 2>/dev/null)
    case "$state" in
        *'digital_output_format=bypass'*) return 0 ;;
    esac
    return 1
}

refresh_manual_formats() {
    local formats mode
    # AudioService restores its force-use state asynchronously after the
    # replacement audio policy service has become visible.
    sleep 6
    module_enabled || return 0
    [ "$(settings get global encoded_surround_output)" = 3 ] || return 0
    formats=$(settings get global encoded_surround_output_enabled_formats) || return 1
    [ "$formats" != null ] || formats=
    mode=$(settings get global db_id_droidlogic_audio_digital_mode) || return 1
    CLASSPATH="$MODDIR/manual.dex" app_process / ManualFormats "$formats" "$mode"
}

native_auto_loaded() {
    local pid hal_inode decoder_inode
    pid=$(pidof android.hardware.audio.service-droidlogic) || return 1
    [ -n "$pid" ] || return 1
    hal_inode=$(stat -c '%i' "$PATCHED_HAL") || return 1
    decoder_inode=$(stat -c '%i' "$PATCHED_DECODER") || return 1
    awk -v hal="$HAL_LIBRARY" -v decoder="$DTS_DECODER_LIBRARY" \
        -v hal_inode="$hal_inode" -v decoder_inode="$decoder_inode" '
        $5 == hal_inode && $6 == hal { hal_found = 1 }
        $5 == decoder_inode && $6 == decoder { decoder_found = 1 }
        END { exit !(hal_found && decoder_found) }
    ' "/proc/$pid/maps"
}

receiver_ready() {
    if [ "$DEVICE" = SNA ]; then
        grep -Eq '^(PCM|MAT|DTS-HD),' "$HDMI_CAP" 2>/dev/null
    else
        grep -q '^DTS-HD,' "$HDMI_CAP" 2>/dev/null &&
            grep -q '^MAT,' "$HDMI_CAP" 2>/dev/null
    fi
}

if ! supported_device || ! supported_firmware ||
        [ "$(policy_hash "$POLICY")" != "$STOCK_SHA" ] ||
        [ "$(policy_hash "$PATCHED")" != "$PATCH_SHA" ]; then
    log_status "Skipping audio changes because the installed firmware or policy differs"
    exit 0
fi

while module_enabled && [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 3; done
module_enabled || exit 0
if [ "$DEVICE" = SNA ] &&
        { [ "$(policy_hash "$HAL_LIBRARY")" != "$HAL_STOCK_SHA" ] ||
          [ "$(policy_hash "$PATCHED_HAL")" != "$HAL_DTS_AUTO_SHA" ] ||
          [ "$(policy_hash "$DTS_DECODER_LIBRARY")" != "$DTS_DECODER_STOCK_SHA" ] ||
          [ "$(policy_hash "$PATCHED_DECODER")" != "$DTS_DECODER_AUTO_SHA" ]; }; then
    log_status "Skipping native Auto because a stock or patched audio library differs"
    exit 0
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

if [ "$DEVICE" = SNA ]; then
    if ! chcon u:object_r:vendor_file:s0 "$PATCHED_DECODER" ||
            ! mount -o bind "$PATCHED_DECODER" "$DTS_DECODER_LIBRARY"; then
        log_status "Unable to mount the DTS-HD packetizer"
        umount -l "$POLICY"
        exit 1
    fi
    if ! chcon u:object_r:vendor_file:s0 "$PATCHED_HAL" ||
            ! mount -o bind "$PATCHED_HAL" "$HAL_LIBRARY"; then
        log_status "Unable to mount the native Auto HAL"
        umount -l "$DTS_DECODER_LIBRARY"
        umount -l "$POLICY"
        exit 1
    fi
fi

if setprop ctl.restart audioserver; then
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
        sleep 1
        current_pid=$(pidof audioserver)
        if [ -n "$current_pid" ] && [ "$current_pid" != "$previous_pid" ] &&
                [ "$(service check media.audio_policy)" = 'Service media.audio_policy: found' ]; then
            if [ "$DEVICE" = SNA ] && native_auto_loaded; then
                configure_dolby_pcm || log_status "Could not enable multichannel Dolby decoding"
                refresh_manual_formats || log_status "Could not refresh manual HDMI profiles"
                log_status "Native Auto HAL, DTS-HD packetizer, and HDMI audio policy loaded for SNA"
                exit 0
            elif [ "$DEVICE" = YOC ] && set_bypass; then
                log_status "HDMI audio policy mounted and BYPASS restored for YOC"
                exit 0
            fi
        fi
    done
fi

log_status "Audio initialization failed; restoring the stock audio files"
if [ "$DEVICE" = SNA ]; then
    umount -l "$HAL_LIBRARY"
    umount -l "$DTS_DECODER_LIBRARY"
fi
umount -l "$POLICY"
setprop ctl.restart audioserver
exit 1
