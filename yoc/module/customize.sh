[ "$BOOTMODE" = true ] && [ "$(id -u)" = 0 ] || abort "! Install from Android with Magisk."
. "$MODPATH/policy.sh"
supported_device && supported_firmware || abort "! YOC URO4.260304.092 only."
. "$MODPATH/native_auto.sh"
. "$MODPATH/dts_hd.sh"
[ -s "$MODPATH/manual.dex" ] && [ ! -e "$MODPATH/setparam.dex" ] || abort "! Incorrect YOC package."
set_perm "$MODPATH/manual.dex" 0 0 0444 || abort "! Cannot set up Manual profiles."
current=$MODULES_DIR/$MODULE_ID
owned() {
    [ -f "$current/$2" ] && [ "$(stat -c '%d:%i' "$1")" = "$(stat -c '%d:%i' "$current/$2")" ]
}
hal=$MODPATH/audio.primary.amlogic.so
dec=$MODPATH/libamladecs.so
case "$(policy_hash "$HAL_LIBRARY")" in
    "$HAL_STOCK_SHA")
        patch_yoc_hal "$HAL_LIBRARY" "$MODPATH/.auto.so" &&
            add_yoc_dts_hd_to_hal "$MODPATH/.auto.so" "$hal" || abort "! HAL verification failed."
        rm -f "$MODPATH/.auto.so"
        ;;
    "$HAL_DTS_AUTO_SHA")
        owned "$HAL_LIBRARY" audio.primary.amlogic.so && cp "$HAL_LIBRARY" "$hal" ||
            abort "! Cannot verify current HAL."
        ;;
    *) abort "! Unexpected YOC HAL. Disable Audio Bypass and reboot before updating." ;;
esac
case "$(policy_hash "$DTS_DECODER_LIBRARY")" in
    "$DTS_DECODER_STOCK_SHA") patch_yoc_dts_decoder "$DTS_DECODER_LIBRARY" "$dec" ||
        abort "! DTS-HD decoder verification failed." ;;
    "$DTS_PRE_MAT_SHA") owned "$DTS_DECODER_LIBRARY" libamladecs.so &&
        upgrade_yoc_decoder "$DTS_DECODER_LIBRARY" "$dec" || abort "! YOC MAT upgrade failed." ;;
    "$DTS_DECODER_AUTO_SHA") owned "$DTS_DECODER_LIBRARY" libamladecs.so && cp "$DTS_DECODER_LIBRARY" "$dec" ||
        abort "! Cannot verify current decoder." ;;
    *) abort "! Unknown YOC audio decoder." ;;
esac
xml=$MODPATH/audio_policy_configuration.xml
case "$(policy_hash "$POLICY")" in
    "$STOCK_SHA") patch_policy > "$xml" || abort "! Cannot prepare YOC policy." ;;
    "$LEGACY_SHA") owned "$POLICY" audio_policy_configuration.xml && patch_policy "$POLICY" > "$xml" ||
        abort "! Cannot verify old YOC policy." ;;
    "$PATCH_SHA") owned "$POLICY" audio_policy_configuration.xml && cp "$POLICY" "$xml" ||
        abort "! Cannot verify current YOC policy." ;;
    *) abort "! Unknown YOC audio policy." ;;
esac
[ "$(policy_hash "$xml")" = "$PATCH_SHA" ] && [ "$(policy_hash "$hal")" = "$HAL_DTS_AUTO_SHA" ] &&
    [ "$(policy_hash "$dec")" = "$DTS_DECODER_AUTO_SHA" ] || abort "! Output digest mismatch."
set_perm "$xml" 0 0 0644 u:object_r:vendor_configs_file:s0 || abort "! XML label failed."
for f in "$hal" "$dec"; do
    set_perm "$f" 0 0 0644 u:object_r:vendor_file:s0 || abort "! Library label failed."
done
ui_print "- YOC native Auto prepared. Reboot with HDMI connected."
