package app.youshiki;

import android.content.Context;
import eu.kanade.tachiyomi.network.NetworkHelper;
import java.io.File;
import java.io.IOException;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.nio.charset.StandardCharsets;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.util.LinkedHashMap;
import java.util.Map;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonElement;
import kotlinx.serialization.json.JsonElementKt;
import kotlinx.serialization.json.JsonObject;
import kotlinx.serialization.json.JsonPrimitive;
import okhttp3.Dns;
import okhttp3.Headers;
import okhttp3.HttpUrl;
import okhttp3.OkHttpClient;
import okhttp3.dnsoverhttps.DnsOverHttps;

/**
 * Public network settings for the engine and the user-agent / DNS-over-HTTPS wiring.
 *
 * <p>Mihon v0.21.2 reads {@code default_user_agent} and {@code doh_provider} once, when it
 * builds the network client. This engine does the same. {@link #configure} writes
 * {@code network.json} under the runtime work root, and the next
 * {@link NetworkHelper} construction reads it. A running client is never mutated, so the
 * result always names the restart requirement.
 *
 * <p>The DoH endpoints and bootstrap addresses are the v0.21.2 {@code DohProviders.kt}
 * values. {@link DnsOverHttps} and {@link okhttp3.dnsoverhttps.BootstrapDns} come from the
 * installed OkHttp jar; no custom resolver or DNS parser exists here.
 */
public final class EngineNetwork {
    /** The pinned NetworkHelper value, kept as the reset target. */
    public static final String DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
                    + " (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36";

    /** Mihon value {@code -1}: keep the runtime DNS path. */
    public static final int DOH_DISABLED = -1;

    private static final String FILE = "network.json";
    private static final Json JSON = Json.Default;
    private static final Doh[] PROVIDERS = new Doh[13];

    static {
        // Same order and endpoints as eu.kanade.tachiyomi.network.DohProviders.
        PROVIDERS[1] = new Doh("https://cloudflare-dns.com/dns-query",
                "162.159.36.1", "162.159.46.1", "1.1.1.1", "1.0.0.1", "162.159.132.53",
                "2606:4700:4700::1111", "2606:4700:4700::1001",
                "2606:4700:4700::0064", "2606:4700:4700::6400");
        PROVIDERS[2] = new Doh("https://dns.google/dns-query",
                "8.8.4.4", "8.8.8.8", "2001:4860:4860::8888", "2001:4860:4860::8844");
        PROVIDERS[3] = new Doh("https://dns-unfiltered.adguard.com/dns-query",
                "94.140.14.140", "94.140.14.141", "2a10:50c0::1:ff", "2a10:50c0::2:ff");
        PROVIDERS[4] = new Doh("https://dns.quad9.net/dns-query",
                "9.9.9.9", "149.112.112.112", "2620:fe::fe", "2620:fe::9");
        PROVIDERS[5] = new Doh("https://dns.alidns.com/dns-query",
                "223.5.5.5", "223.6.6.6", "2400:3200::1", "2400:3200:baba::1");
        PROVIDERS[6] = new Doh("https://doh.pub/dns-query",
                "1.12.12.12", "120.53.53.53");
        PROVIDERS[7] = new Doh("https://doh.360.cn/dns-query",
                "101.226.4.6", "218.30.118.6", "123.125.81.6", "140.207.198.6",
                "180.163.249.75", "101.199.113.208", "36.99.170.86");
        PROVIDERS[8] = new Doh("https://dns.twnic.tw/dns-query",
                "101.101.101.101", "2001:de4::101", "2001:de4::102");
        // The upstream literal has a leading space; HttpUrl trims it to this URL.
        PROVIDERS[9] = new Doh("https://dns.mullvad.net/dns-query",
                "194.242.2.2", "2a07:e340::2");
        PROVIDERS[10] = new Doh("https://freedns.controld.com/p0",
                "76.76.2.0", "76.76.10.0", "2606:1a40::", "2606:1a40:1::");
        PROVIDERS[11] = new Doh("https://dns.njal.la/dns-query",
                "95.215.19.53", "2001:67c:2354:2::53");
        PROVIDERS[12] = new Doh("https://free.shecan.ir/dns-query",
                "178.22.122.100", "185.51.200.2");
    }

    private EngineNetwork() {}

    /**
     * Writes one complete network setting and returns JSON. Both fields are required, so a
     * partial or malformed object never changes the stored value. The new value takes effect
     * when the next {@link NetworkHelper} is constructed.
     *
     * @param workDirectory the work root that {@link Engine#prepare} receives;
     *     the file lands in its {@code Runtime} directory
     * @param json {@code {"userAgent":"...","dohProvider":2}}
     */
    public static synchronized String configure(String workDirectory, String json) {
        try {
            Path root = runtimeRoot(workDirectory);
            JsonObject object = parseObject(json);
            for (String key : object.keySet()) {
                if (!"userAgent".equals(key) && !"dohProvider".equals(key)) {
                    throw new IllegalArgumentException("unknown network setting: " + key);
                }
            }
            if (!object.containsKey("userAgent") || !object.containsKey("dohProvider")) {
                throw new IllegalArgumentException(
                        "userAgent and dohProvider are both required");
            }
            String userAgent = string(object, "userAgent");
            int provider = integer(object, "dohProvider");
            validateUserAgent(userAgent);
            validateProvider(provider);
            Profile next = new Profile(userAgent, provider);
            write(root, next);
            return json(next, true);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /** Reads the stored network setting, or the defaults when no file exists. */
    public static String read(String workDirectory) {
        try {
            return json(load(runtimeRoot(workDirectory).toFile()), false);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /** The documented EngineSupport hook: one configured helper for the runtime root. */
    public static NetworkHelper networkHelper(Context context, File runtimeRoot) {
        return new NetworkHelper(context, runtimeRoot);
    }

    /**
     * Reads {@code network.json}. A missing file means the proven defaults. A damaged file
     * throws, so {@link #read} reports it instead of showing invented values.
     */
    public static Profile load(File runtimeRoot) {
        Path file = (runtimeRoot == null ? new File(".") : runtimeRoot).toPath().resolve(FILE);
        if (!Files.isRegularFile(file)) return defaults();
        String text;
        try {
            text = Files.readString(file, StandardCharsets.UTF_8);
        } catch (IOException error) {
            throw new IllegalArgumentException("cannot read " + file + ": " + error.getMessage(),
                    error);
        }
        JsonObject object = parseObject(text);
        for (String key : object.keySet()) {
            if (!"version".equals(key) && !"userAgent".equals(key)
                    && !"dohProvider".equals(key)) {
                throw new IllegalArgumentException("unknown network setting in file: " + key);
            }
        }
        int version = integer(object, "version");
        if (version != 1) {
            throw new IllegalArgumentException("unsupported network setting version: " + version);
        }
        String userAgent = string(object, "userAgent");
        int provider = integer(object, "dohProvider");
        validateUserAgent(userAgent);
        validateProvider(provider);
        return new Profile(userAgent, provider);
    }

    /** The values used when no setting exists. */
    public static Profile defaults() {
        return new Profile("", DOH_DISABLED);
    }

    /**
     * Builds the installed OkHttp DoH resolver. The resolver client keeps the provider's
     * bootstrap addresses, so the DoH hostname resolves without the OS resolver.
     */
    public static Dns dns(OkHttpClient client, int provider) {
        if (provider == DOH_DISABLED) return Dns.SYSTEM;
        Doh doh = provider(provider);
        if (client == null) throw new NullPointerException("client");
        InetAddress[] bootstrap = new InetAddress[doh.bootstrap.length];
        for (int i = 0; i < bootstrap.length; i++) {
            try {
                bootstrap[i] = InetAddress.getByName(doh.bootstrap[i]);
            } catch (UnknownHostException error) {
                // Each entry is a numeric literal, so this is a broken runtime, not a lookup.
                throw new IllegalStateException(
                        "cannot parse DoH bootstrap address " + doh.bootstrap[i], error);
            }
        }
        return new DnsOverHttps.Builder()
                .client(client)
                .url(HttpUrl.get(doh.url))
                .bootstrapDnsHosts(bootstrap)
                .build();
    }

    public static boolean validProvider(int provider) {
        return provider == DOH_DISABLED || (provider >= 1 && provider <= PROVIDERS.length - 1);
    }

    private static Doh provider(int provider) {
        if (!validProvider(provider)) {
            throw new IllegalArgumentException(
                    "DoH provider must be " + DOH_DISABLED + " or 1..12: " + provider);
        }
        Doh doh = PROVIDERS[provider];
        if (doh == null) {
            throw new IllegalArgumentException("DoH provider has no endpoint: " + provider);
        }
        return doh;
    }

    private static Path runtimeRoot(String workDirectory) {
        if (workDirectory == null || workDirectory.isBlank()) {
            throw new IllegalArgumentException("workDirectory is required");
        }
        return Paths.get(workDirectory).resolve("Runtime");
    }

    private static JsonObject parseObject(String json) {
        if (json == null || json.isBlank()) {
            throw new IllegalArgumentException("network setting must be a JSON object");
        }
        JsonElement parsed;
        try {
            parsed = JSON.parseToJsonElement(json);
        } catch (RuntimeException error) {
            throw new IllegalArgumentException("invalid network setting JSON: "
                    + error.getMessage(), error);
        }
        if (!(parsed instanceof JsonObject object)) {
            throw new IllegalArgumentException("network setting must be a JSON object");
        }
        return object;
    }

    private static String string(JsonObject object, String key) {
        JsonElement element = object.get(key);
        if (!(element instanceof JsonPrimitive primitive) || !primitive.isString()) {
            throw new IllegalArgumentException(key + " must be a string");
        }
        return primitive.getContent();
    }

    private static int integer(JsonObject object, String key) {
        JsonElement element = object.get(key);
        if (!(element instanceof JsonPrimitive primitive) || primitive.isString()) {
            throw new IllegalArgumentException(key + " must be an integer");
        }
        try {
            return Integer.parseInt(primitive.getContent());
        } catch (NumberFormatException error) {
            throw new IllegalArgumentException(key + " must be an integer", error);
        }
    }

    /** OkHttp owns the header rules. An empty value means "use the proven default". */
    private static void validateUserAgent(String userAgent) {
        try {
            new Headers.Builder().add("User-Agent", userAgent);
        } catch (IllegalArgumentException invalid) {
            throw new IllegalArgumentException("invalid User-Agent header: "
                    + invalid.getMessage(), invalid);
        }
    }

    private static void validateProvider(int provider) {
        if (!validProvider(provider)) {
            throw new IllegalArgumentException(
                    "DoH provider must be " + DOH_DISABLED + " or 1..12: " + provider);
        }
    }

    private static void write(Path root, Profile profile) throws IOException {
        Files.createDirectories(root);
        Map<String, JsonElement> data = new LinkedHashMap<>();
        data.put("version", JsonElementKt.JsonPrimitive(Integer.valueOf(1)));
        data.put("userAgent", JsonElementKt.JsonPrimitive(profile.userAgentString()));
        data.put("dohProvider", JsonElementKt.JsonPrimitive(Integer.valueOf(profile.dohProvider())));
        Path target = root.resolve(FILE);
        Path temp = root.resolve(FILE + ".tmp");
        Files.writeString(temp, new JsonObject(data).toString(), StandardCharsets.UTF_8);
        try {
            Files.move(temp, target, StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING);
        } catch (AtomicMoveNotSupportedException unsupported) {
            Files.move(temp, target, StandardCopyOption.REPLACE_EXISTING);
        }
    }

    private static String json(Profile profile, boolean restartRequired) {
        Map<String, JsonElement> out = new LinkedHashMap<>();
        out.put("ok", JsonElementKt.JsonPrimitive(true));
        out.put("userAgent", JsonElementKt.JsonPrimitive(profile.userAgentString()));
        out.put("effectiveUserAgent", JsonElementKt.JsonPrimitive(profile.effectiveUserAgent()));
        out.put("dohProvider", JsonElementKt.JsonPrimitive(Integer.valueOf(profile.dohProvider())));
        out.put("defaultUserAgent", JsonElementKt.JsonPrimitive(DEFAULT_USER_AGENT));
        if (restartRequired) out.put("restartRequired", JsonElementKt.JsonPrimitive(true));
        return new JsonObject(out).toString();
    }

    private static String error(Throwable error) {
        Map<String, JsonElement> out = new LinkedHashMap<>();
        out.put("ok", JsonElementKt.JsonPrimitive(false));
        String message = error.getMessage();
        if (message == null || message.isBlank()) message = error.getClass().getSimpleName();
        out.put("error", JsonElementKt.JsonPrimitive(message));
        return new JsonObject(out).toString();
    }

    /** The stored values. {@code userAgent} keeps the empty reset marker. */
    public static final class Profile {
        private final String userAgent;
        private final int dohProvider;

        Profile(String userAgent, int dohProvider) {
            this.userAgent = userAgent;
            this.dohProvider = dohProvider;
        }

        public String userAgentString() {
            return userAgent;
        }

        public int dohProvider() {
            return dohProvider;
        }

        public String effectiveUserAgent() {
            String trimmed = userAgent == null ? "" : userAgent.trim();
            return trimmed.isEmpty() ? DEFAULT_USER_AGENT : trimmed;
        }
    }

    private static final class Doh {
        final String url;
        final String[] bootstrap;

        Doh(String url, String... bootstrap) {
            this.url = url;
            this.bootstrap = bootstrap;
        }
    }
}
