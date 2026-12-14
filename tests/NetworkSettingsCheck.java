package dev.youshiki.check;

import android.content.ContextWrapper;
import android.content.SharedPreferences;
import app.youshiki.EngineNetwork;
import com.sun.net.httpserver.HttpServer;
import eu.kanade.tachiyomi.network.NetworkHelper;
import java.io.File;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.atomic.AtomicReference;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonElement;
import kotlinx.serialization.json.JsonObject;
import kotlinx.serialization.json.JsonPrimitive;
import okhttp3.Cookie;
import okhttp3.Dns;
import okhttp3.HttpUrl;
import okhttp3.Request;
import okhttp3.Response;
import okhttp3.dnsoverhttps.DnsOverHttps;

/**
 * Runnable check for P108 network settings: user agent and DNS over HTTPS.
 *
 * <pre>
 * javac -encoding UTF-8 -cp /tmp/youshiki-suwayomi.jar -d /tmp/network-check \
 *   engine/src/main/java/app/youshiki/EngineNetwork.java \
 *   engine/src/main/java/eu/kanade/tachiyomi/network/NetworkHelper.java \
 *   tests/NetworkSettingsCheck.java
 * java -cp /tmp/network-check:/tmp/youshiki-suwayomi.jar dev.youshiki.check.NetworkSettingsCheck
 * </pre>
 *
 * <p>The check runs real OkHttp clients against a local server. It proves:
 * <ol>
 *   <li>The stored user agent reaches the request header of a new client.</li>
 *   <li>Each of the twelve provider choices sets the installed OkHttp {@link DnsOverHttps}
 *       with the v0.21.2 endpoint and bootstrap addresses. Disabled keeps {@link Dns#SYSTEM}.
 *   <li>An invalid or partial setting writes nothing, so the previous setting stays active.
 *   <li>Empty user agent resets to the pinned default. Configure reports the restart need,
 *       and an already-built client keeps its old setting until the next construction.</li>
 *   <li>A damaged file is reported by read(), and the next valid configure repairs it.</li>
 * </ol>
 *
 * <p>No internet request is made. The provider checks read the installed resolver's URL and
 * bootstrap list, which is the path OkHttp uses; the client never falls back to the OS
 * resolver when a DoH resolver is set.
 */
public final class NetworkSettingsCheck {
    private static final Json JSON = Json.Default;
    private static final String[] URLS = {
        null,
        "https://cloudflare-dns.com/dns-query",
        "https://dns.google/dns-query",
        "https://dns-unfiltered.adguard.com/dns-query",
        "https://dns.quad9.net/dns-query",
        "https://dns.alidns.com/dns-query",
        "https://doh.pub/dns-query",
        "https://doh.360.cn/dns-query",
        "https://dns.twnic.tw/dns-query",
        "https://dns.mullvad.net/dns-query",
        "https://freedns.controld.com/p0",
        "https://dns.njal.la/dns-query",
        "https://free.shecan.ir/dns-query",
    };
    private static final int[] BOOTSTRAP_COUNTS = {0, 9, 4, 4, 4, 4, 2, 7, 3, 2, 4, 2, 2};
    private static final AtomicReference<String> USER_AGENT = new AtomicReference<>();
    private static final java.util.concurrent.atomic.AtomicInteger SEQUENCE =
            new java.util.concurrent.atomic.AtomicInteger();

    private NetworkSettingsCheck() {}

    public static void main(String[] args) throws Exception {
        Path root = Files.createTempDirectory("youshiki-network-check");
        Path runtime = root.resolve("Runtime");
        Path config = runtime.resolve("network.json");
        TestContext context = new TestContext(runtime.toFile());

        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/probe", exchange -> {
            USER_AGENT.set(exchange.getRequestHeaders().getFirst("User-Agent"));
            byte[] body = "ok".getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, body.length);
            try (OutputStream out = exchange.getResponseBody()) {
                out.write(body);
            }
        });
        server.start();
        String probe = "http://127.0.0.1:" + server.getAddress().getPort() + "/probe";
        try {
            JsonObject initial = parse(EngineNetwork.read(root.toString()));
            check(bool(initial, "ok"), "default read failed");
            check("".equals(string(initial, "userAgent")), "default user agent is not empty");
            check(-1 == integer(initial, "dohProvider"), "default provider is not disabled");

            // 1. The unconfigured path is unchanged: system DNS and the pinned user agent.
            NetworkHelper before = new NetworkHelper(context);
            check(before.getClient().dns() == Dns.SYSTEM, "default client changed its DNS");
            check(before.getClient().connectTimeoutMillis() == 30_000, "connect timeout changed");
            check(before.getClient().readTimeoutMillis() == 30_000, "read timeout changed");
            check(before.getClient().callTimeoutMillis() == 120_000, "call timeout changed");
            check(before.getClient().cache() != null
                    && before.getClient().cache().maxSize() == 5L * 1024L * 1024L,
                    "network cache changed");
            check(hasInterceptor(before.getClient().interceptors(),
                    "eu.kanade.tachiyomi.network.interceptor.UncaughtExceptionInterceptor"),
                    "uncaught-exception interceptor missing");
            check(hasInterceptor(before.getClient().interceptors(),
                    "eu.kanade.tachiyomi.network.interceptor.UserAgentInterceptor"),
                    "user-agent interceptor missing");
            check(hasInterceptor(before.getClient().interceptors(),
                    "eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor"),
                    "Cloudflare interceptor missing");
            check(hasInterceptor(before.getClient().networkInterceptors(),
                    "okhttp3.logging.HttpLoggingInterceptor"),
                    "network logging changed");
            HttpUrl example = HttpUrl.get("https://example.com/");
            Cookie cookie = Cookie.parse(example, "sid=check; Path=/");
            check(cookie != null, "cookie fixture did not parse");
            before.getClient().cookieJar().saveFromResponse(example, List.of(cookie));
            check(before.getClient().cookieJar().loadForRequest(example).stream()
                    .anyMatch(loaded -> "sid".equals(loaded.name())),
                    "cookie jar did not keep a cookie");
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(request(before, probe)),
                    "default user agent did not reach the request");
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(before.defaultUserAgentProvider()),
                    "default provider value changed");
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(before.getUserAgentFlow().getValue()),
                    "default flow value changed");

            // 2. One real setting. Both fields are stored and the next client reads them.
            String valid = "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":2}";
            JsonObject saved = parse(EngineNetwork.configure(root.toString(), valid));
            check(bool(saved, "ok"), "valid setting rejected");
            check(bool(saved, "restartRequired"), "configure did not name the restart need");
            check("CheckAgent/1.0".equals(string(saved, "effectiveUserAgent")),
                    "saved effective user agent");
            check(2 == integer(saved, "dohProvider"), "saved provider");
            check(Files.isRegularFile(config), "network.json missing");
            check(!Files.exists(runtime.resolve("network.json.tmp")), "temporary file left behind");

            JsonObject read = parse(EngineNetwork.read(root.toString()));
            check(bool(read, "ok"), "read rejected the stored setting");
            check("CheckAgent/1.0".equals(string(read, "userAgent")), "read user agent");
            check(2 == integer(read, "dohProvider"), "read provider");

            // The client built before the change keeps the old value; this is the restart.
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(request(before, probe)),
                    "a running client changed without a restart");

            NetworkHelper google = new NetworkHelper(context);
            check("CheckAgent/1.0".equals(request(google, probe)),
                    "new client did not send the stored user agent");
            check("CheckAgent/1.0".equals(google.getUserAgentFlow().getValue()),
                    "configured flow value changed");
            DnsOverHttps doh = (DnsOverHttps) google.getClient().dns();
            check(URLS[2].equals(doh.url().toString()), "Google endpoint changed");
            checkBootstrap(doh, "dns.google", 4);
            check("8.8.4.4".equals(bootstrap(doh, "dns.google").get(0).getHostAddress()),
                    "Google bootstrap order changed");

            // 3. Invalid settings never replace a working one.
            byte[] previous = Files.readAllBytes(config);
            String[] invalid = {
                "{}",
                "{\"userAgent\":\"CheckAgent/1.0\"}",
                "{\"dohProvider\":2}",
                "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":13}",
                "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":0}",
                "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":\"2\"}",
                "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":2.5}",
                "{\"userAgent\":\"bad\\nua\",\"dohProvider\":2}",
                "{\"userAgent\":123,\"dohProvider\":2}",
                "{\"userAgent\":null,\"dohProvider\":2}",
                "{\"userAgent\":\"CheckAgent/1.0\",\"dohProvider\":2,\"extra\":true}",
                "null",
                "[]",
                "not json",
                "",
            };
            for (String bad : invalid) {
                JsonObject result = parse(EngineNetwork.configure(root.toString(), bad));
                check(!bool(result, "ok"), "invalid setting accepted: " + bad);
                check(Arrays.equals(previous, Files.readAllBytes(config)),
                        "invalid setting changed the file: " + bad);
                JsonObject after = parse(EngineNetwork.read(root.toString()));
                check("CheckAgent/1.0".equals(string(after, "userAgent")),
                        "invalid setting changed the user agent: " + bad);
                check(2 == integer(after, "dohProvider"),
                        "invalid setting changed the provider: " + bad);
            }
            JsonObject nullJson = parse(EngineNetwork.configure(root.toString(), null));
            check(!bool(nullJson, "ok"), "null setting accepted");
            JsonObject nullRoot = parse(EngineNetwork.configure(null, valid));
            check(!bool(nullRoot, "ok"), "null work root accepted");

            // 4. Every v0.21.2 provider choice sets that exact endpoint and bootstrap list.
            for (int provider = 1; provider < URLS.length; provider++) {
                String setting = "{\"userAgent\":\"Provider/" + provider
                        + "\",\"dohProvider\":" + provider + "}";
                JsonObject result = parse(EngineNetwork.configure(root.toString(), setting));
                check(bool(result, "ok"), "provider " + provider + " rejected");
                NetworkHelper helper = new NetworkHelper(context);
                check(helper.getClient().dns() instanceof DnsOverHttps,
                        "provider " + provider + " did not install DoH");
                DnsOverHttps installed = (DnsOverHttps) helper.getClient().dns();
                check(URLS[provider].equals(installed.url().toString()),
                        "provider " + provider + " endpoint: " + installed.url());
                checkBootstrap(installed, installed.url().host(), BOOTSTRAP_COUNTS[provider]);
            }

            // 5. Empty user agent resets to the pinned default; disabled restores system DNS.
            String reset = "{\"userAgent\":\"\",\"dohProvider\":-1}";
            JsonObject resetResult = parse(EngineNetwork.configure(root.toString(), reset));
            check(bool(resetResult, "ok"), "reset rejected");
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(string(resetResult, "effectiveUserAgent")),
                    "empty user agent did not report the default");
            NetworkHelper disabled = new NetworkHelper(context);
            check(disabled.getClient().dns() == Dns.SYSTEM, "disabled did not restore system DNS");
            check(EngineNetwork.DEFAULT_USER_AGENT.equals(request(disabled, probe)),
                    "empty user agent did not reset the header");

            // 6. A damaged file is reported, and a valid configure repairs it.
            Files.writeString(config, "{broken", StandardCharsets.UTF_8);
            JsonObject damaged = parse(EngineNetwork.read(root.toString()));
            check(!bool(damaged, "ok"), "damaged file reported as valid");
            NetworkHelper fallback = new NetworkHelper(context);
            check(fallback.getClient().dns() == Dns.SYSTEM,
                    "damaged file changed the default DNS path");
            JsonObject repaired = parse(EngineNetwork.configure(root.toString(), valid));
            check(bool(repaired, "ok"), "configure did not repair the damaged file");
            check(bool(parse(EngineNetwork.read(root.toString())), "ok"),
                    "repaired file unreadable");
        } finally {
            server.stop(0);
        }
        System.out.println("PASS network settings: user agent reaches the request, all 12 DoH"
                + " providers install OkHttp DnsOverHttps with bootstrap addresses, disabled keeps"
                + " system DNS, invalid and partial settings write nothing, reset and restart work");
    }

    private static void checkBootstrap(DnsOverHttps doh, String host, int expected)
            throws Exception {
        List<InetAddress> addresses = bootstrap(doh, host);
        check(addresses.size() == expected,
                "provider " + doh.url() + " bootstrap count " + addresses.size()
                        + " != " + expected);
        Dns inner = doh.client().dns();
        check(inner != Dns.SYSTEM, "DoH client fell back to system DNS for " + host);
        check("okhttp3.dnsoverhttps.BootstrapDns".equals(inner.getClass().getName()),
                "DoH client did not use the bootstrap resolver for " + host);
    }

    /** BootstrapDns returns the configured servers for the DoH hostname; no network call. */
    private static List<InetAddress> bootstrap(DnsOverHttps doh, String host) throws Exception {
        return doh.client().dns().lookup(host);
    }

    private static String request(NetworkHelper helper, String url) throws IOException {
        USER_AGENT.set(null);
        String unique = url + (url.contains("?") ? "&" : "?") + "n=" + SEQUENCE.incrementAndGet();
        Request request = new Request.Builder().url(unique).build();
        try (Response response = helper.getClient().newCall(request).execute()) {
            check(response.code() == 200, "probe returned " + response.code());
            if (response.body() != null) response.body().close();
        }
        String seen = USER_AGENT.get();
        check(seen != null, "probe did not receive a User-Agent header");
        return seen;
    }

    private static JsonObject parse(String json) {
        JsonElement parsed = JSON.parseToJsonElement(json);
        check(parsed instanceof JsonObject, "reply is not a JSON object: " + json);
        return (JsonObject) parsed;
    }

    private static boolean bool(JsonObject object, String key) {
        JsonElement value = object.get(key);
        return value instanceof JsonPrimitive primitive
                && !primitive.isString()
                && "true".equals(primitive.getContent());
    }

    private static String string(JsonObject object, String key) {
        JsonElement value = object.get(key);
        check(value instanceof JsonPrimitive primitive && primitive.isString(),
                "missing string field: " + key);
        return ((JsonPrimitive) value).getContent();
    }

    private static int integer(JsonObject object, String key) {
        JsonElement value = object.get(key);
        check(value instanceof JsonPrimitive primitive && !primitive.isString(),
                "missing integer field: " + key);
        return Integer.parseInt(((JsonPrimitive) value).getContent());
    }

    private static boolean hasInterceptor(List<okhttp3.Interceptor> interceptors, String name) {
        return interceptors.stream().anyMatch(item -> item.getClass().getName().equals(name));
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    /** A Context with real files/cache directories and an in-memory preference store. */
    private static final class TestContext extends ContextWrapper {
        private final File root;
        private final MemoryPreferences preferences = new MemoryPreferences();

        TestContext(File root) {
            super(null);
            this.root = root;
            root.mkdirs();
        }

        @Override
        public File getFilesDir() {
            return new File(root, "files");
        }

        @Override
        public File getCacheDir() {
            return new File(root, "cache");
        }

        @Override
        public SharedPreferences getSharedPreferences(String name, int mode) {
            return preferences;
        }
    }

    private static final class MemoryPreferences implements SharedPreferences {
        private final Map<String, Object> values = new LinkedHashMap<>();

        @Override
        public Map<String, ?> getAll() {
            return values;
        }

        @Override
        public String getString(String key, String fallback) {
            Object value = values.get(key);
            return value instanceof String text ? text : fallback;
        }

        @Override
        public Set<String> getStringSet(String key, Set<String> fallback) {
            Object value = values.get(key);
            if (value instanceof Set<?> set) {
                List<String> strings = new ArrayList<>();
                for (Object item : set) strings.add(String.valueOf(item));
                return Set.copyOf(strings);
            }
            return fallback;
        }

        @Override
        public int getInt(String key, int fallback) {
            Object value = values.get(key);
            return value instanceof Integer number ? number : fallback;
        }

        @Override
        public long getLong(String key, long fallback) {
            Object value = values.get(key);
            return value instanceof Long number ? number : fallback;
        }

        @Override
        public float getFloat(String key, float fallback) {
            Object value = values.get(key);
            return value instanceof Float number ? number : fallback;
        }

        @Override
        public boolean getBoolean(String key, boolean fallback) {
            Object value = values.get(key);
            return value instanceof Boolean flag ? flag : fallback;
        }

        @Override
        public boolean contains(String key) {
            return values.containsKey(key);
        }

        @Override
        public Editor edit() {
            return new Editor() {
                @Override
                public Editor putString(String key, String value) {
                    values.put(key, value);
                    return this;
                }

                @Override
                public Editor putStringSet(String key, Set<String> value) {
                    values.put(key, value == null ? null : Set.copyOf(value));
                    return this;
                }

                @Override
                public Editor putInt(String key, int value) {
                    values.put(key, value);
                    return this;
                }

                @Override
                public Editor putLong(String key, long value) {
                    values.put(key, value);
                    return this;
                }

                @Override
                public Editor putFloat(String key, float value) {
                    values.put(key, value);
                    return this;
                }

                @Override
                public Editor putBoolean(String key, boolean value) {
                    values.put(key, value);
                    return this;
                }

                @Override
                public Editor remove(String key) {
                    values.remove(key);
                    return this;
                }

                @Override
                public Editor clear() {
                    values.clear();
                    return this;
                }

                @Override
                public boolean commit() {
                    return true;
                }

                @Override
                public void apply() {}
            };
        }

        @Override
        public void registerOnSharedPreferenceChangeListener(
                OnSharedPreferenceChangeListener listener) {}

        @Override
        public void unregisterOnSharedPreferenceChangeListener(
                OnSharedPreferenceChangeListener listener) {}
    }
}
