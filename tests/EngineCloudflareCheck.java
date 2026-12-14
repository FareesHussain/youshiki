package app.youshiki;

import com.sun.net.httpserver.HttpServer;
import eu.kanade.tachiyomi.network.interceptor.CloudflareChallengeException;
import eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import kotlin.Unit;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.Response;

/**
 * Check for the Cloudflare path, no account and no device:
 * /opt/homebrew/opt/openjdk/bin/javac -cp Java/YoushikiEngine.jar -d /tmp/youshiki-java-checks tests/EngineCloudflareCheck.java
 * /opt/homebrew/opt/openjdk/bin/java -cp /tmp/youshiki-java-checks:Java/YoushikiEngine.jar app.youshiki.EngineCloudflareCheck
 *
 * A real loopback server answers one page normally and one with a Cloudflare challenge. A blocked
 * request must throw {@link CloudflareChallengeException} that names the page, so the app can open
 * it in the system WebView. A cookie the browser takes from that page must reach the engine jar.
 */
public final class EngineCloudflareCheck {
    private static int failures;

    private EngineCloudflareCheck() {}

    public static void main(String[] args) throws Exception {
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        String base = "http://127.0.0.1:" + server.getAddress().getPort();
        server.createContext("/ok", exchange -> {
            byte[] body = "fine".getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, body.length);
            try (var output = exchange.getResponseBody()) {
                output.write(body);
            }
        });
        server.createContext("/challenge", exchange -> {
            byte[] body = "<html>Just a moment...</html>".getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Server", "cloudflare");
            exchange.getResponseHeaders().set("cf-mitigated", "challenge");
            exchange.sendResponseHeaders(503, body.length);
            try (var output = exchange.getResponseBody()) {
                output.write(body);
            }
        });
        server.start();
        try {
            OkHttpClient client = new OkHttpClient.Builder()
                    .addInterceptor(new CloudflareInterceptor(value -> Unit.INSTANCE))
                    .build();

            try (Response response = client.newCall(
                    new Request.Builder().url(base + "/ok").build()).execute()) {
                check(response.code() == 200, "a normal page passes through");
            }

            boolean threw = false;
            try {
                client.newCall(new Request.Builder().url(base + "/challenge").build()).execute()
                        .close();
            } catch (CloudflareChallengeException challenge) {
                threw = true;
                check(challenge.code == 503, "the error carries the status: " + challenge.code);
                check(challenge.url.equals(base + "/challenge"),
                        "the error carries the page: " + challenge.url);
                check(challenge.getMessage().equals(base + "/challenge"),
                        "the message is only the page: " + challenge.getMessage());
            }
            check(threw, "a challenge throws CloudflareChallengeException");
        } finally {
            server.stop(0);
        }

        Path work = Files.createTempDirectory("youshiki-cloudflare-check");
        String prepared = Engine.prepare(work.toString());
        check(prepared.contains("\"ok\":true"), "prepare: " + prepared);
        Engine.clearCookies("");
        String put = Engine.putCookie("https://weebcentral.com/chapters", "cf_clearance",
                "token-value", ".weebcentral.com", "/", "1");
        check(put.contains("\"ok\":true"), "putCookie: " + put);
        check(put.contains("\"domain\":\"weebcentral.com\""), "putCookie keeps the domain: " + put);
        check(put.contains("\"stored\":true"), "the engine jar holds the cookie: " + put);
        String cleared = Engine.clearCookies("");
        check(cleared.contains("\"cleared\":1"), "clearCookies removes it: " + cleared);

        if (failures == 0) {
            System.out.println("[check] ok: all Cloudflare checks pass");
        } else {
            System.out.println("[check] FAIL: " + failures + " check(s)");
            System.exit(1);
        }
    }

    private static void check(boolean condition, String name) {
        if (condition) {
            System.out.println("[check] ok: " + name);
        } else {
            System.out.println("[check] FAIL: " + name);
            failures++;
        }
    }
}
