package android.graphics;

/**
 * Minimal Paint stub for extension compatibility.
 *
 * <p>The stock Suwayomi Paint class links against java.awt to measure text on a
 * desktop JVM. iOS has no java.desktop module. Extensions use Paint only as a
 * type for text layout; this stub keeps class loading working without AWT.</p>
 */
public class Paint {
    public static final int ANTI_ALIAS_FLAG = 1;
    public static final int FILTER_BITMAP_FLAG = 2;
    public static final int DITHER_FLAG = 4;
    public static final int UNDERLINE_TEXT_FLAG = 8;
    public static final int STRIKE_THRU_TEXT_FLAG = 16;
    public static final int FAKE_BOLD_TEXT_FLAG = 32;
    public static final int LINEAR_TEXT_FLAG = 64;
    public static final int SUBPIXEL_TEXT_FLAG = 128;

    private int color;
    private float textSize;
    private float strokeWidth;

    public Paint() {}

    public Paint(int flags) {}

    public Paint(Paint other) {
        if (other != null) {
            color = other.color;
            textSize = other.textSize;
            strokeWidth = other.strokeWidth;
        }
    }

    public void reset() {}
    public void set(Paint other) {}
    public void setAntiAlias(boolean value) {}
    public boolean isAntiAlias() { return true; }
    public void setDither(boolean value) {}
    public boolean isDither() { return false; }
    public void setFilterBitmap(boolean value) {}
    public boolean isFilterBitmap() { return false; }
    public void setColor(int value) { color = value; }
    public int getColor() { return color; }
    public int getAlpha() { return (color >>> 24) & 0xff; }
    public void setAlpha(int value) { color = (value << 24) | (color & 0x00ffffff); }
    public void setTextSize(float value) { textSize = value; }
    public float getTextSize() { return textSize; }
    public void setStrokeWidth(float value) { strokeWidth = value; }
    public float getStrokeWidth() { return strokeWidth; }
    public float measureText(String text) { return 0f; }
    public float measureText(CharSequence text, int start, int end) { return 0f; }
    public float measureText(String text, int start, int end) { return 0f; }
    public void getTextBounds(String text, int start, int end, Rect bounds) { if (bounds != null) bounds.set(0, 0, 0, 0); }
    public float getFontSpacing() { return 0f; }
    public float ascent() { return 0f; }
    public float descent() { return 0f; }
    public Typeface setTypeface(Typeface typeface) { return typeface; }
}
