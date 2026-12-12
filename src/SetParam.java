public class SetParam {
    // Usage: app_process / SetParam "key=value"   (no args: prints the HAL's answer for digital_output_format)
    public static void main(String[] a) throws Exception {
        Class<?> as = Class.forName("android.media.AudioSystem");
        if (a.length > 0) {
            int r = (Integer) as.getMethod("setParameters", String.class).invoke(null, a[0]);
            System.out.println("setParameters(" + a[0] + ") = " + r);
        }
        String k = a.length > 1 ? a[1] : "digital_output_format";
        System.out.println("getParameters(" + k + ") = " + as.getMethod("getParameters", String.class).invoke(null, k));
    }
}
