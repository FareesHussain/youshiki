package android.graphics;

/** Minimal Bitmap used by extension image interceptors. */
public class Bitmap {
    public enum Config { ARGB_8888, RGB_565, ALPHA_8 }
    public enum CompressFormat { PNG, JPEG, WEBP }
    private final int width;
    private final int height;
    private Bitmap(int width, int height) { this.width = width; this.height = height; }
    public static Bitmap createBitmap(int width, int height, Config config) { return new Bitmap(width, height); }
    public int getWidth() { return width; }
    public int getHeight() { return height; }
}
