package android.text;

/** Minimal HTML-to-text conversion; strips tags, keeps entities simple. */
public final class Html {
    private Html() {}
    public static Spanned fromHtml(String source) { return new SpannedString(strip(source)); }
    public static Spanned fromHtml(String source, int flags) { return fromHtml(source); }
    private static String strip(String source) {
        if (source == null) return "";
        return source.replaceAll("<[^>]*>", "")
                .replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">")
                .replace("&quot;", "\"").replace("&#39;", "'");
    }
}
