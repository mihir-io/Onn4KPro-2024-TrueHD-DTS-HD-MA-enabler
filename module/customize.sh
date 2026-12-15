SKIPUNZIP=0

[ "${BOOTMODE:-false}" = true ] && [ "$(id -u)" = 0 ] ||
    abort "! Install on the running device with Magisk. Recovery installs are unsupported."

. "$MODPATH/policy.sh"
supported_device ||
    abort "! This module requires an onn 4K Pro (SNA) or onn 4K Streaming Box (YOC)."
supported_firmware ||
    abort "! The Android and vendor builds must match stock onn URO4.260304.092 (16202347)."
if [ "$DEVICE" = SNA ]; then
    [ -s "$MODPATH/manual.dex" ] || abort "! Missing manual HDMI profile support."
    set_perm "$MODPATH/manual.dex" 0 0 0444 || abort "! Could not prepare manual HDMI profiles."
    rm -f "$MODPATH/setparam.dex" || abort "! Could not discard the YOC audio helper."
    . "$MODPATH/native_auto.sh"
    . "$MODPATH/dts_hd.sh"

    verify_current_overlay() {
        [ -f "$2" ] && [ "$(stat -c '%d:%i' "$1")" = "$(stat -c '%d:%i' "$2")" ] ||
            abort "! An unrecognized vendor audio overlay is active. Reboot before installing."
    }

    current=$MODULES_DIR/$MODULE_ID
    patched_hal=$MODPATH/audio.primary.amlogic.so
    patched_decoder=$MODPATH/libamladecs.so
    truehd_hal=$MODPATH/.truehd-intermediate.so
    case "$(policy_hash "$HAL_LIBRARY")" in
        "$HAL_STOCK_SHA")
            patch_jarvis_hal "$HAL_LIBRARY" "$truehd_hal" &&
                add_jarvis_dts_hd_to_hal "$truehd_hal" "$patched_hal" ||
                abort "! Could not verify the generated native Auto HAL."
            rm -f "$truehd_hal"
            ;;
        "$HAL_AUTO_SHA")
            verify_current_overlay "$HAL_LIBRARY" "$current/audio.primary.amlogic.so"
            add_jarvis_dts_hd_to_hal "$HAL_LIBRARY" "$patched_hal" ||
                abort "! Could not add DTS-HD to the TrueHD HAL."
            ;;
        "$HAL_DTS_V241_SHA")
            verify_current_overlay "$HAL_LIBRARY" "$current/audio.primary.amlogic.so"
            add_jarvis_hdmi_profiles "$HAL_LIBRARY" "$patched_hal" ||
                abort "! Could not upgrade the HDMI capability checks."
            ;;
        "$HAL_DTS_V250_SHA")
            verify_current_overlay "$HAL_LIBRARY" "$current/audio.primary.amlogic.so"
            add_jarvis_multichannel_pcm "$HAL_LIBRARY" "$patched_hal" ||
                abort "! Could not upgrade the multichannel PCM route."
            ;;
        "$HAL_DTS_AUTO_SHA")
            verify_current_overlay "$HAL_LIBRARY" "$current/audio.primary.amlogic.so"
            cp "$HAL_LIBRARY" "$patched_hal" || abort "! Could not copy the native Auto HAL."
            ;;
        *) abort "! The active audio HAL differs from the tested Jarvis HAL." ;;
    esac

    case "$(policy_hash "$DTS_DECODER_LIBRARY")" in
        "$DTS_DECODER_STOCK_SHA")
            patch_jarvis_dts_decoder "$DTS_DECODER_LIBRARY" "$patched_decoder" ||
                abort "! Could not verify the generated DTS-HD packetizer."
            ;;
        "$DTS_DECODER_AUTO_SHA")
            verify_current_overlay "$DTS_DECODER_LIBRARY" "$current/libamladecs.so"
            cp "$DTS_DECODER_LIBRARY" "$patched_decoder" ||
                abort "! Could not copy the current DTS-HD packetizer."
            ;;
        *) abort "! The active DTS decoder differs from the tested Jarvis decoder." ;;
    esac
    for file in "$patched_hal" "$patched_decoder"; do
        set_perm "$file" 0 0 0644 u:object_r:vendor_file:s0 ||
            abort "! Could not label the native Auto libraries."
    done
else
    rm -f "$MODPATH/manual.dex" || abort "! Could not discard the SNA profile helper."
    [ -s "$MODPATH/setparam.dex" ] || abort "! The YOC install requires the HDMI bypass helper."
    set_perm "$MODPATH/setparam.dex" 0 0 0644 ||
        abort "! Could not set permissions for the YOC bypass helper."
fi

active_hash=$(policy_hash "$POLICY") || abort "! Could not read the stock audio policy."
case "$active_hash" in
    "$STOCK_SHA")
        patch_policy > "$MODPATH/audio_policy_configuration.xml" ||
            abort "! Could not prepare the audio policy."
        ;;
    "$PATCH_SHA"|"${V250_PATCH_SHA:-}"|"${STATIC_PATCH_SHA:-}"|"${PREVIOUS_PATCH_SHA:-}")
        # An upgrade may already have one of our matching policy files mounted.
        active_inode=$(stat -c '%d:%i' "$POLICY") || abort "! Could not identify the active audio policy."
        owned_overlay=false
        for id in "$MODULE_ID" "$LEGACY_ID"; do
            [ -n "$id" ] || continue
            current=$MODULES_DIR/$id/audio_policy_configuration.xml
            if [ -f "$current" ] && [ "$(stat -c '%d:%i' "$current")" = "$active_inode" ]; then
                if [ "$active_hash" = "$PATCH_SHA" ]; then
                    cp "$current" "$MODPATH/audio_policy_configuration.xml" ||
                        abort "! Could not copy the existing module policy."
                else
                    patch_policy "$current" > "$MODPATH/audio_policy_configuration.xml" ||
                        abort "! Could not upgrade the existing HDMI audio policy."
                fi
                owned_overlay=true
                break
            fi
        done
        [ "$owned_overlay" = true ] ||
            abort "! An unrecognized policy overlay is active. Remove it and reboot before installing."
        ;;
    *)
        abort "! The installed audio policy differs from the tested stock ROM."
        ;;
esac
[ "$(policy_hash "$MODPATH/audio_policy_configuration.xml")" = "$PATCH_SHA" ] ||
    abort "! The generated audio policy differs from the tested policy for $DEVICE."

set_perm "$MODPATH/audio_policy_configuration.xml" 0 0 0644 u:object_r:vendor_configs_file:s0 ||
    abort "! Could not label the HDMI audio policy."

# Disable the older split companion so its late-start service cannot mount a
# second copy of the policy or restart audioserver independently.
if [ -n "$LEGACY_ID" ]; then
    for legacy in "$MODULES_DIR/$LEGACY_ID" "$MODULES_UPDATE_DIR/$LEGACY_ID"; do
        if [ -f "$legacy/module.prop" ] && grep -Fxq "id=$LEGACY_ID" "$legacy/module.prop"; then
            touch "$legacy/disable" || abort "! Disable the old DTS-HD companion and retry."
            ui_print "- Disabled the old DTS-HD companion"
        fi
    done
fi
ui_print "- The lossless HDMI profiles will apply after reboot"
[ "$DEVICE" != SNA ] || ui_print "- TrueHD and DTS-HD in native Auto will apply after reboot"
