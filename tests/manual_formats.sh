#!/bin/sh
# Exercise the one-time SNA refresh without an Android device.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/onn-manual.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/android/media"
cat > "$work/android/media/AudioSystem.java" <<'JAVA'
package android.media;

import java.util.Map;

public class AudioSystem {
    public static final int FOR_ENCODED_SURROUND = 6;
    public static final int FORCE_ENCODED_SURROUND_MANUAL = 15;
    public static int state, toggles;
    public static boolean enabled;
    public static String key;

    public static int getForceUse(int usage) {
        if (usage != FOR_ENCODED_SURROUND) throw new AssertionError();
        return state;
    }

    public static int setParameters(String value) {
        key = value;
        return 0;
    }

    public static int getSurroundFormats(Map<Integer, Boolean> formats) {
        formats.put(6, enabled);
        return 0;
    }

    public static int setSurroundFormatEnabled(int format, boolean flag) {
        if (format != 6 || enabled == flag) throw new AssertionError();
        enabled = flag;
        toggles++;
        return 0;
    }
}
JAVA

cat > "$work/Check.java" <<'JAVA'
import android.media.AudioSystem;
import java.util.Objects;

class Check {
    static void check(int state, int mode, String list) throws Exception {
        boolean enabled = list.contains("6");
        AudioSystem.enabled = enabled;
        AudioSystem.key = null;
        AudioSystem.toggles = 0;
        AudioSystem.state = state;
        ManualFormats.main(new String[]{list, Integer.toString(mode)});

        String expected = null;
        if (state == 15 && (mode == 1 || mode == 2)) {
            expected = "hal_param_digital_audio_subformat=" + list + ";hdmi_format=7";
        }
        if (!Objects.equals(expected, AudioSystem.key) || enabled != AudioSystem.enabled ||
                AudioSystem.toggles != (state == 15 ? 2 : 0)) {
            throw new AssertionError("state=" + state + " mode=" + mode + " formats=" + list);
        }
    }

    public static void main(String[] args) throws Exception {
        int cases = 0;
        for (int state : new int[]{0, 13, 15}) {
            for (int mode : new int[]{0, 1, 2, 3}) {
                for (String list : new String[]{"", "5", "5,6,14"}) {
                    check(state, mode, list);
                    cases++;
                }
            }
        }
        System.out.println(cases + " startup combinations passed");
    }
}
JAVA
javac --release 8 -d "$work" "$work/android/media/AudioSystem.java" \
    "$work/Check.java" src/ManualFormats.java
java -cp "$work" Check
