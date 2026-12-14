package android.text;

/** Minimal Spanned implementation. */
public class SpannedString implements Spanned {
    private final String value;
    public SpannedString(String value) { this.value = value; }
    @Override public int length() { return value.length(); }
    @Override public char charAt(int index) { return value.charAt(index); }
    @Override public CharSequence subSequence(int start, int end) { return value.subSequence(start, end); }
    @Override public String toString() { return value; }
}
