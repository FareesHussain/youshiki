package dev.youshiki.check;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Proxy;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HexFormat;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;
import okhttp3.CompressionInterceptor;
import okhttp3.Gzip;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.Response;
import okhttp3.brotli.Brotli;
import okhttp3.zstd.Zstd;

/**
 * Run with {@code scripts/check-http-compression.sh}.
 *
 * <p>Drives the engine's OkHttp client against a local HTTP endpoint that sends real gzip and
 * Brotli bodies. The client is built the same way Weeb Central and NHentai.to build theirs:
 * {@code new CompressionInterceptor(Brotli, Gzip, Zstd)}. The check proves three things:
 *
 * <ol>
 *   <li>Supported encodings decode through the interceptor path (gzip and br).
 *   <li>The zstd codec, whose native library has no iOS build, is not offered. Repeated calls
 *       on one client, and a second client, still work after the failed zstd probe.
 *   <li>A caller-provided {@code Accept-Encoding} and {@code Range} reach the server unchanged,
 *       and the caller's own header wins over the interceptor.
 * </ol>
 *
 * <p>The brotli body is a fixed RFC 7932 stream, made with
 * {@code node -e 'zlib.brotliCompressSync(...)'} and checked with the shipped decoder.
 */
public final class HttpCompressionCheck {
    private static final byte[] PAYLOAD =
            "Youshiki: shared HTTP codec check. The quick brown fox jumps over the lazy dog. 0123456789."
                    .getBytes(StandardCharsets.UTF_8);
    private static final byte[] BROTLI_BODY = HexFormat.of().parseHex(
            "1b5a000004a2fe7ea40b74f37ea4706344c3061cb807c3a403e060330d1b636709d2e847255daea3ed8"
                    + "6cec7e192ae0257b1161742d056c4fa92efcb33532f2ffd35ad07cb5ded3719b731fb3fcaa51194a61ba66"
                    + "53bae27");
    private static final int RANGE_BYTES = 4;

    private static final Map<String, String> ACCEPT_ENCODING = new ConcurrentHashMap<>();
    private static final Map<String, String> RANGE = new ConcurrentHashMap<>();

    private HttpCompressionCheck() {}

    public static void main(String[] args) throws Exception {
        // The iOS runtime reports os.name=darwin and os.arch=aarch64. The zstd-kmp loader
        // rejects that pair with "Unsupported OS: darwin (arch=aarch64)", which is the device
        // failure. Use the same values here so this host check runs the device condition.
        System.setProperty("os.name", "darwin");

        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", HttpCompressionCheck::handle);
        server.start();
        String base = "http://127.0.0.1:" + server.getAddress().getPort();
        try {
            OkHttpClient client = newClient();

            Result gzip = get(client, base + "/gzip");
            check(Arrays.equals(gzip.body, PAYLOAD), "gzip response did not decode");
            checkAccepted("/gzip", "first");

            // A second call on the same client. Before the fix the zstd initializer failed on the
            // first call and every later call got NoClassDefFoundError from the poisoned class.
            Result again = get(client, base + "/gzip");
            check(Arrays.equals(again.body, PAYLOAD), "second gzip response did not decode");
            checkAccepted("/gzip", "repeated");

            // A new client after the failed probe still offers only working codecs.
            OkHttpClient next = newClient();
            Result brotli = get(next, base + "/brotli");
            check(Arrays.equals(brotli.body, PAYLOAD), "br response did not decode");
            checkAccepted("/brotli", "brotli");

            // Caller header wins: the interceptor leaves it alone and does not decode the body.
            Result explicit = get(next, base + "/explicit", "Accept-Encoding", "gzip");
            check("gzip".equals(ACCEPT_ENCODING.get("/explicit")),
                    "caller Accept-Encoding changed: " + ACCEPT_ENCODING.get("/explicit"));
            check(!Arrays.equals(explicit.body, PAYLOAD),
                    "caller Accept-Encoding request was decoded by the interceptor");
            check(Arrays.equals(gunzip(explicit.body), PAYLOAD),
                    "caller Accept-Encoding body was not real gzip");

            // Range reaches the server unchanged and the partial body stays partial.
            Result range = get(next, base + "/range", "Range", "bytes=0-" + (RANGE_BYTES - 1));
            check(range.code == 206, "range request returned " + range.code);
            check(("bytes=0-" + (RANGE_BYTES - 1)).equals(RANGE.get("/range")),
                    "Range header changed: " + RANGE.get("/range"));
            check(Arrays.equals(range.body, Arrays.copyOf(PAYLOAD, RANGE_BYTES)),
                    "range body mismatch");
            checkAccepted("/range", "range");

            checkZstdInitializerNeverRan();
        } finally {
            server.stop(0);
        }
        System.out.println("PASS http compression: gzip decoded, br decoded, zstd not offered,"
                + " repeated calls ok, caller headers kept");
    }

    private static OkHttpClient newClient() {
        return new OkHttpClient.Builder()
                .proxy(Proxy.NO_PROXY)
                .addInterceptor(new CompressionInterceptor(Brotli.INSTANCE, Gzip.INSTANCE, Zstd.INSTANCE))
                .build();
    }

    private static Result get(OkHttpClient client, String url, String... headers) throws IOException {
        Request.Builder request = new Request.Builder().url(url);
        for (int i = 0; i < headers.length; i += 2) request.header(headers[i], headers[i + 1]);
        try (Response response = client.newCall(request.build()).execute()) {
            byte[] body = response.body() == null ? new byte[0] : response.body().bytes();
            return new Result(response.code(), body);
        }
    }

    /** The algorithm list the two installed extensions pass, after the platform filter. */
    private static void checkAccepted(String path, String label) {
        String encoding = ACCEPT_ENCODING.get(path);
        String[] tokens = encoding == null ? new String[0] : encoding.split("\\s*,\\s*");
        check(Arrays.equals(tokens, new String[] {"br", "gzip"}),
                "unexpected " + label + " Accept-Encoding: " + encoding);
    }

    private static void handle(HttpExchange exchange) throws IOException {
        String path = exchange.getRequestURI().getPath();
        String encoding = exchange.getRequestHeaders().getFirst("Accept-Encoding");
        String range = exchange.getRequestHeaders().getFirst("Range");
        if (encoding != null) ACCEPT_ENCODING.put(path, encoding);
        if (range != null) RANGE.put(path, range);
        switch (path) {
            case "/gzip", "/explicit" -> respond(exchange, 200, gzip(PAYLOAD), "gzip");
            case "/brotli" -> respond(exchange, 200, BROTLI_BODY, "br");
            case "/range" -> {
                exchange.getResponseHeaders().set("Content-Range",
                        "bytes 0-" + (RANGE_BYTES - 1) + "/" + PAYLOAD.length);
                respond(exchange, 206, Arrays.copyOf(PAYLOAD, RANGE_BYTES), null);
            }
            default -> respond(exchange, 404, new byte[0], null);
        }
    }

    private static void respond(HttpExchange exchange, int code, byte[] body, String encoding)
            throws IOException {
        exchange.getResponseHeaders().set("Content-Type", "text/plain; charset=utf-8");
        if (encoding != null) exchange.getResponseHeaders().set("Content-Encoding", encoding);
        exchange.sendResponseHeaders(code, body.length);
        try (OutputStream out = exchange.getResponseBody()) {
            out.write(body);
        }
    }

    private static byte[] gzip(byte[] plain) throws IOException {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try (GZIPOutputStream out = new GZIPOutputStream(bytes)) {
            out.write(plain);
        }
        return bytes.toByteArray();
    }

    private static byte[] gunzip(byte[] compressed) throws IOException {
        try (GZIPInputStream in = new GZIPInputStream(new ByteArrayInputStream(compressed))) {
            return in.readAllBytes();
        }
    }

    /**
     * The final proof: the zstd JNI class was never initialized. A class whose initializer already
     * ran and failed throws {@link NoClassDefFoundError} here, so that error names the bug.
     */
    private static void checkZstdInitializerNeverRan() {
        try {
            Class.forName("com.squareup.zstd.JniZstdKt", true, HttpCompressionCheck.class.getClassLoader());
            System.out.println("      zstd native library loaded on this platform");
        } catch (ExceptionInInitializerError firstFailure) {
            check(firstFailure.getCause() != null, "zstd initializer failed with no cause");
            System.out.println("      zstd native library unavailable: " + firstFailure.getCause());
        } catch (NoClassDefFoundError poisoned) {
            throw new AssertionError(
                    "the zstd initializer already ran and poisoned the class: " + poisoned);
        } catch (ClassNotFoundException absent) {
            System.out.println("      zstd class absent from the engine jar");
        }
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private record Result(int code, byte[] body) {}
}
