package app.youshiki;

import androidx.preference.EditTextPreference;

import java.io.RandomAccessFile;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;

/**
 * Local check for the image cache and preference-input ABI. No network, no extension.
 *
 * <pre>
 * javac -encoding UTF-8 -cp Java/YoushikiEngine.jar -d /tmp/image-check \
 *   tests/EngineImageCheck.java
 * java -cp /tmp/image-check:Java/YoushikiEngine.jar app.youshiki.EngineImageCheck
 * </pre>
 *
 * <p>It proves:
 * <ol>
 *   <li>A cached image with the URL-derived key is served with no source lookup or network.
 *   <li>A malformed cached body is deleted and never returned as success.
 *   <li>An oversize cached body is deleted before any read.
 *   <li>imageTo rejects traversal and absolute paths before source lookup.
 *   <li>OnBindEditTextListener has the exact android.widget.EditText descriptor.
 * </ol>
 */
public final class EngineImageCheck {
    private static final byte[] PNG = {
            (byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0
    };
    private static final long MAX_IMAGE_BYTES = 32L * 1024L * 1024L;

    private EngineImageCheck() {}

    public static void main(String[] args) throws Exception {
        Method bind = EditTextPreference.OnBindEditTextListener.class
                .getMethod("onBindEditText", android.widget.EditText.class);
        check(bind.getReturnType() == void.class, "bind listener returns void");
        android.widget.EditText.class.getMethod("setInputType", int.class);
        android.widget.EditText.class.getMethod("addTextChangedListener",
                android.text.TextWatcher.class);

        Path work = Files.createTempDirectory("youshiki-image-check");
        String prepared = Engine.prepare(work.toString());
        check(ok(prepared), "prepare: " + prepared);
        String sourceId = "check.source#0";
        String url = "https://example.test/page/1";

        Path pages = work.resolve("Pages");
        Path covers = work.resolve("Covers");
        Files.createDirectories(pages);
        Files.createDirectories(covers);
        String key = key(sourceId, url);

        Path page = pages.resolve(key + ".img");
        Files.write(page, PNG);
        String cached = Engine.image(sourceId, url);
        check(ok(cached), "cached image: " + cached);
        check(string(cached, "path").equals("Pages/" + key + ".img"),
                "cached page path: " + cached);
        check(number(cached, "bytes") == PNG.length, "cached byte count");

        Path cover = covers.resolve(key + ".img");
        Files.write(cover, PNG);
        String cachedCover = Engine.cover(sourceId, url);
        check(ok(cachedCover), "cached cover: " + cachedCover);
        check(string(cachedCover, "path").equals("Covers/" + key + ".img"),
                "cached cover path: " + cachedCover);

        Path corrupt = pages.resolve(key(sourceId, url + "/bad") + ".img");
        Files.write(corrupt, "not-an-image!!".getBytes(StandardCharsets.UTF_8));
        String bad = Engine.image(sourceId, url + "/bad");
        check(!ok(bad), "malformed cache must fail: " + bad);
        check(!Files.exists(corrupt), "malformed cache file is deleted");

        Path huge = pages.resolve(key(sourceId, url + "/huge") + ".img");
        try (RandomAccessFile file = new RandomAccessFile(huge.toFile(), "rw")) {
            file.setLength(MAX_IMAGE_BYTES + 1);
        }
        String oversize = Engine.image(sourceId, url + "/huge");
        check(!ok(oversize), "oversize cache must fail: " + oversize);
        check(!Files.exists(huge), "oversize cache file is deleted");

        String traversal = Engine.imageTo(sourceId, url, "../escape.img");
        check(!ok(traversal), "traversal must fail: " + traversal);
        check(string(traversal, "error").contains("escapes Downloads"),
                "traversal error names Downloads: " + traversal);
        String absolute = Engine.imageTo(sourceId, url, "/tmp/escape.img");
        check(!ok(absolute), "absolute path must fail: " + absolute);
        String empty = Engine.imageTo(sourceId, url, "");
        check(!ok(empty), "empty path must fail: " + empty);

        System.out.println("EngineImageCheck passed");
    }

    private static String key(String sourceId, String url) throws Exception {
        byte[] input = (sourceId + "\u001F" + url).getBytes(StandardCharsets.UTF_8);
        return java.util.HexFormat.of().formatHex(
                MessageDigest.getInstance("SHA-256").digest(input));
    }

    private static boolean ok(String json) {
        return json.contains("\"ok\":true");
    }

    private static String string(String json, String key) {
        java.util.regex.Matcher matcher = java.util.regex.Pattern
                .compile("\"" + key + "\":\"((?:[^\"\\\\]|\\\\.)*)\"").matcher(json);
        return matcher.find() ? matcher.group(1) : "";
    }

    private static long number(String json, String key) {
        java.util.regex.Matcher matcher = java.util.regex.Pattern
                .compile("\"" + key + "\":(\\d+)").matcher(json);
        return matcher.find() ? Long.parseLong(matcher.group(1)) : -1;
    }

    private static void check(boolean condition, String message) {
        if (!condition) {
            throw new AssertionError(message);
        }
    }
}
