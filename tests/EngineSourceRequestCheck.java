package app.youshiki;

import com.sun.net.httpserver.HttpServer;
import eu.kanade.tachiyomi.source.online.HttpSource;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import okhttp3.Cookie;
import okhttp3.CookieJar;
import okhttp3.Headers;
import okhttp3.HttpUrl;
import okhttp3.OkHttpClient;

/**
 * Real loopback HTTP check, no account:
 * /opt/homebrew/opt/openjdk/bin/javac -cp Java/YoushikiEngine.jar -d /tmp/youshiki-java-checks tests/EngineSourceRequestCheck.java
 * /opt/homebrew/opt/openjdk/bin/java -cp /tmp/youshiki-java-checks:Java/YoushikiEngine.jar app.youshiki.EngineSourceRequestCheck
 */
public final class EngineSourceRequestCheck {
    public static void main(String[] args) throws Exception {
        var server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        String base = "http://127.0.0.1:" + server.getAddress().getPort();
        var leaked = new AtomicInteger();
        server.createContext("/", exchange -> {
            byte[] response = "{\"chapters\":12}".getBytes(StandardCharsets.UTF_8);
            int status = 200;
            String path = exchange.getRequestURI().getPath();
            if (path.equals("/leak")) leaked.incrementAndGet();
            if (!"Basic Zml4dHVyZTpmaXh0dXJl".equals(exchange.getRequestHeaders().getFirst("Authorization"))
                    || !"yes".equals(exchange.getRequestHeaders().getFirst("X-Source-Client"))
                    || !"session=fixture".equals(exchange.getRequestHeaders().getFirst("Cookie"))) status = 401;
            if (path.equals("/redirect")) {
                exchange.getResponseHeaders().set("Location", base + "/leak");
                status = 302;
            }
            if (path.equals("/large") || path.equals("/stream")) response = new byte[1024 * 1024 + 1];
            exchange.getRequestBody().readAllBytes();
            exchange.sendResponseHeaders(status, path.equals("/stream") ? 0 : response.length);
            try (var output = exchange.getResponseBody()) { output.write(response); }
            catch (IOException expectedWhenLimitClosesConnection) { }
            exchange.close();
        });
        var client = new OkHttpClient.Builder()
                .addInterceptor(chain -> chain.proceed(chain.request().newBuilder()
                        .header("X-Source-Client", "yes").build()))
                .cookieJar(new CookieJar() {
                    public void saveFromResponse(HttpUrl url, List<Cookie> cookies) { }
                    public List<Cookie> loadForRequest(HttpUrl url) {
                        return List.of(new Cookie.Builder().name("session").value("fixture")
                                .hostOnlyDomain(url.host()).build());
                    }
                }).build();
        var source = new HttpSource() {
            public String getBaseUrl() { return base; }
            public String getName() { return "Source request check"; }
            public String getLang() { return "en"; }
            public boolean getSupportsLatest() { return false; }
            public OkHttpClient getClient() { return client; }
            protected Headers.Builder headersBuilder() {
                return new Headers.Builder().add("Authorization", "Basic Zml4dHVyZTpmaXh0dXJl");
            }
        };
        server.start();
        try {
            for (String method : List.of("GET", "POST", "PUT")) {
                Map<String, Object> result = Engine.sourceRequest(source, method, base + "/progress",
                        method.equals("GET") ? "" : "{\"progress\":12}");
                require(result.get("status").equals(200), "source authentication, interceptor and cookie survive " + method);
                require(result.get("body").equals("{\"chapters\":12}"), "server response reaches the tracker");
            }
            require(Engine.sourceRequest(source, "GET", base + "/redirect", "").get("status").equals(302),
                    "redirect reaches the caller for an explicit server URL fix");
            require(leaked.get() == 0, "redirect sends no source credentials to another URL");
            reject(() -> Engine.sourceRequest(source, "GET", "https://127.0.0.1:" + server.getAddress().getPort(), ""));
            reject(() -> Engine.sourceRequest(source, "GET", base.replace("127.0.0.1", "localhost"), ""));
            reject(() -> Engine.sourceRequest(source, "GET", "http://127.0.0.1:1/", ""));
            reject(() -> Engine.sourceRequest(source, "GET", base.replace("http://", "http://user:secret@"), ""));
            reject(() -> Engine.sourceRequest(source, "GET", base + "/#fragment", ""));
            reject(() -> Engine.sourceRequest(source, "DELETE", base, ""));
            reject(() -> Engine.sourceRequest(source, "GET", base, "{}"));
            reject(() -> Engine.sourceRequest(source, "POST", base, "x".repeat(1024 * 1024 + 1)));
            reject(() -> Engine.sourceRequest(source, "GET", base + "/large", ""));
            reject(() -> Engine.sourceRequest(source, "GET", base + "/stream", ""));
            System.out.println("PASS source HTTP: real authentication, source interceptor, cookies, GET/POST/PUT, origin, redirects and byte limits");
        } finally {
            server.stop(0);
            client.dispatcher().executorService().shutdownNow();
            client.connectionPool().evictAll();
        }
    }

    private static void reject(java.util.concurrent.Callable<?> request) throws Exception {
        try { request.call(); }
        catch (IllegalArgumentException | IOException expected) { return; }
        throw new AssertionError("unsafe source request was accepted");
    }
    private static void require(boolean value, String message) {
        if (!value) throw new AssertionError(message);
    }
}
