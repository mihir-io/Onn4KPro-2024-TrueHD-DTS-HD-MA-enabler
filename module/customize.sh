SKIPUNZIP=0

[ "${BOOTMODE:-false}" = true ] && [ "$(id -u)" = 0 ] ||
    abort "! Install on the running device with Magisk. Recovery installs are unsupported."

. "$MODPATH/policy.sh"
supported_device ||
    abort "! This module requires the 2024 onn 4K Pro (SNA, Amlogic S905X4)."
supported_firmware ||
    abort "! The Android and vendor builds must match stock onn URO4.260304.092 (16202347)."
[ -s "$MODPATH/setparam.dex" ] || abort "! The ZIP is missing the HDMI bypass helper."

active_hash=$(policy_hash "$POLICY") || abort "! Could not read the stock audio policy."
case "$active_hash" in
    "$STOCK_SHA")
        awk '
            /<devicePort tagName="HDMI Out" type="AUDIO_DEVICE_OUT_AUX_DIGITAL" role="sink">$/ {
                sub(/>$/, " encodedFormats=\"AUDIO_FORMAT_DTS_HD\">")
            }
            { print }
            /<mixPort name="direct output" role="source" flags="AUDIO_OUTPUT_FLAG_DIRECT">$/ {
                direct = 1
                next
            }
            direct {
                if ($0 ~ /<profile name=""\/>$/) {
                    print "                    <profile name=\"dtshd raw\" format=\"AUDIO_FORMAT_DTS_HD\""
                    print "                             samplingRates=\"48000 96000 192000\""
                    print "                             channelMasks=\"AUDIO_CHANNEL_OUT_5POINT1 AUDIO_CHANNEL_OUT_7POINT1\"/>"
                }
                direct = 0
            }
            /<format name="AUDIO_FORMAT_DTS" \/>$/ {
                print "            <format name=\"AUDIO_FORMAT_DTS_HD\" />"
            }
        ' "$POLICY" > "$MODPATH/audio_policy_configuration.xml" ||
            abort "! Could not prepare the audio policy."
        ;;
    "$PATCH_SHA")
        # An upgrade may already have one of our matching policy files mounted.
        active_inode=$(stat -c '%d:%i' "$POLICY") || abort "! Could not identify the active audio policy."
        owned_overlay=false
        for id in onn-truehd-sna "$LEGACY_ID"; do
            current=$MODULES_DIR/$id/audio_policy_configuration.xml
            if [ -f "$current" ] && [ "$(stat -c '%d:%i' "$current")" = "$active_inode" ]; then
                cp "$current" "$MODPATH/audio_policy_configuration.xml" ||
                    abort "! Could not copy the existing module policy."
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
    abort "! The generated audio policy differs from the tested DTS-HD profile."

set_perm "$MODPATH/setparam.dex" 0 0 0644 || abort "! Could not set permissions for the bypass helper."
set_perm "$MODPATH/audio_policy_configuration.xml" 0 0 0644 u:object_r:vendor_configs_file:s0 ||
    abort "! Could not label the DTS-HD policy."

# Disable the older split companion so its late-start service cannot mount a
# second copy of the policy or restart audioserver independently.
for legacy in "$MODULES_DIR/$LEGACY_ID" "$MODULES_UPDATE_DIR/$LEGACY_ID"; do
    if [ -f "$legacy/module.prop" ] && grep -Fxq "id=$LEGACY_ID" "$legacy/module.prop"; then
        touch "$legacy/disable" || abort "! Disable the old DTS-HD companion and retry."
        ui_print "- Disabled the old DTS-HD companion"
    fi
done
ui_print "- TrueHD and the DTS-HD direct profile will apply after reboot"
