package android.text;

/** Minimal StaticLayout; the desktop AWT implementation is not used on iOS. */
public class StaticLayout extends Layout {
    public StaticLayout(CharSequence source, TextPaint paint, int width,
                        Layout.Alignment align, float spacingMult, float spacingAdd,
                        boolean includePad) {
        super(0);
    }
    public StaticLayout(CharSequence source, TextPaint paint, int width,
                        Layout.Alignment align, float spacingMult, float spacingAdd,
                        boolean includePad, boolean ellipsize) {
        super(0);
    }
}
