import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.Map;

/** One-shot SNA policy repair after audioserver replaces the stock profiles. */
public final class ManualFormats {
    public static void main(String[] args) throws Exception {
        if (args.length != 2 || !args[0].matches("([0-9]{1,3}(,[0-9]{1,3})*)?")) {
            throw new IllegalArgumentException("Expected manual audio formats and output mode");
        }
        Class<?> audio = Class.forName("android.media.AudioSystem");
        int usage = audio.getField("FOR_ENCODED_SURROUND").getInt(null);
        int manual = audio.getField("FORCE_ENCODED_SURROUND_MANUAL").getInt(null);
        Method get = audio.getMethod("getForceUse", int.class);
        if ((Integer) get.invoke(null, usage) != manual) return;

        // Replay the vendor's normal Manual parameter only for Automatic or
        // Manual output. Leave Passthrough and any unrecognized modes alone.
        if (args[1].equals("1") || args[1].equals("2")) {
            String key = "hal_param_digital_audio_subformat=" + args[0] + ";hdmi_format=7";
            if ((Integer) audio.getMethod("setParameters", String.class).invoke(null, key) != 0) {
                throw new IllegalStateException("Could not apply the HDMI manual list");
            }
        }

        // After a server restart a correct manual list can coexist with
        // stale direct profiles. Invalidate the HDMI cache using one reversible
        // in-memory transition. Never write the Settings database.
        Map<Integer, Boolean> formats = new HashMap<>();
        audio.getMethod("getSurroundFormats", Map.class).invoke(null, formats);
        Boolean enabled = formats.get(6); // ENCODING_E_AC3 on the verified SNA firmware
        if (enabled == null || (Integer) get.invoke(null, usage) != manual) return;
        Method set = audio.getMethod("setSurroundFormatEnabled", int.class, boolean.class);
        try {
            if ((Integer) set.invoke(null, 6, !enabled) != 0) {
                throw new IllegalStateException("Could not refresh HDMI profiles");
            }
        } finally {
            if ((Integer) set.invoke(null, 6, enabled) != 0) {
                throw new IllegalStateException("Could not restore HDMI profiles");
            }
        }
    }
}
