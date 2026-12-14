package android.graphics;

/** Minimal Canvas; methods are no-ops until a source asks for rendered output. */
public class Canvas {
    public Canvas() {}
    public Canvas(Bitmap bitmap) {}
    public void drawColor(int color) {}
    public void drawText(CharSequence text, float x, float y, Paint paint) {}
    public void drawText(String text, float x, float y, Paint paint) {}
    public int save() { return 0; }
    public void restore() {}
    public void translate(float dx, float dy) {}
}
