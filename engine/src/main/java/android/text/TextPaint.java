package android.text;

/** TextPaint token; no text measurement is needed for search or image URLs. */
public class TextPaint extends android.graphics.Paint {
    public TextPaint() {}
    public TextPaint(int flags) { super(flags); }
    public TextPaint(android.graphics.Paint base) { super(base); }
}
