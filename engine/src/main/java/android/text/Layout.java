package android.text;

/** Minimal Layout base class; text rendering is outside this engine probe. */
public class Layout {
    public enum Alignment { ALIGN_NORMAL, ALIGN_CENTER, ALIGN_OPPOSITE }
    private final int height;
    protected Layout(int height) { this.height = height; }
    public int getHeight() { return height; }
    public int getWidth() { return 0; }
}
