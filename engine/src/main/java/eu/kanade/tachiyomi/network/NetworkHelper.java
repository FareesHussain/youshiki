package eu.kanade.tachiyomi.network;

import android.content.Context;
import app.youshiki.EngineNetwork;
import eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor;
import eu.kanade.tachiyomi.network.interceptor.UncaughtExceptionInterceptor;
import eu.kanade.tachiyomi.network.interceptor.UserAgentInterceptor;
import io.github.oshai.kotlinlogging.KLogger;
import io.github.oshai.kotlinlogging.KotlinLogging;
import java.io.File;
import java.io.IOException;
import java.net.CookieHandler;
import java.net.CookieManager;
import java.net.CookiePolicy;
import java.nio.file.Files;
import java.util.concurrent.TimeUnit;
import kotlin.Unit;
import kotlin.jvm.functions.Function0;
import kotlin.jvm.functions.Function1;
import kotlinx.coroutines.flow.FlowKt;
import kotlinx.coroutines.flow.MutableStateFlow;
import kotlinx.coroutines.flow.StateFlow;
import kotlinx.coroutines.flow.StateFlowKt;
import okhttp3.Cache;
import okhttp3.OkHttpClient;
import okhttp3.logging.HttpLoggingInterceptor;

/**
 * ABI-compatible replacement for the pinned {@code NetworkHelper} class.
 *
 * <p>The installed class has no setter for its user agent and no DNS hook. Its bytecode
 * proves both: {@code userAgent} is a private {@code MutableStateFlow} with only
 * {@code getUserAgentFlow()}, and {@code getClient()} builds one immutable client with no
 * {@code dns(...)} call. The public surface here stays identical:
 * {@code NetworkHelper(Context)}, {@code getCookieStore()}, {@code getUserAgentFlow()},
 * {@code defaultUserAgentProvider()}, {@code getClient()} and {@code getCloudflareClient()}.
 *
 * <p>Every client part comes from the installed jar: the persistent cookie store and jar,
 * the same timeouts, cache size, uncaught-exception interceptor, user-agent interceptor,
 * BASIC network logging and Cloudflare interceptor. The only additions read
 * {@link EngineNetwork}: the user agent starts from the stored value, and a selected
 * provider sets the client DNS to the installed OkHttp {@code DnsOverHttps}.
 *
 * <p>The installed constructor also starts a flow collector that unregisters Suwayomi's
 * source cache after a live user-agent change. This engine loads and owns sources in
 * EngineSupport, so no request reads that cache; the flow itself still changes and its
 * observers still see the new value. Reaching Suwayomi's server classes from here would
 * pull the server graph into the engine closure for no request benefit.
 */
public final class NetworkHelper {
    private final PersistentCookieStore cookieStore;
    private final MutableStateFlow<String> userAgent;
    private final StateFlow<String> userAgentFlow;
    private final int dohProvider;
    private volatile OkHttpClient client;

    /** ABI constructor. Reads {@code network.json} from the runtime root above files/. */
    public NetworkHelper(Context context) {
        this(context, defaultRoot(context));
    }

    /** Explicit-root constructor for the engine integration and the local check. */
    public NetworkHelper(Context context, File runtimeRoot) {
        if (context == null) throw new NullPointerException("context");
        this.cookieStore = new PersistentCookieStore(context);
        EngineNetwork.Profile profile;
        try {
            profile = EngineNetwork.load(runtimeRoot);
        } catch (RuntimeException damaged) {
            // A damaged file must not stop every source from loading. The proven defaults
            // keep the current network path; read() still reports the damaged value.
            System.err.println("[youshiki] network setting ignored: " + damaged.getMessage());
            profile = EngineNetwork.defaults();
        }
        this.dohProvider = profile.dohProvider();
        this.userAgent = StateFlowKt.MutableStateFlow(profile.effectiveUserAgent());
        this.userAgentFlow = FlowKt.asStateFlow(userAgent);
        CookieHandler.setDefault(new CookieManager(cookieStore, CookiePolicy.ACCEPT_ALL));
    }

    public PersistentCookieStore getCookieStore() {
        return cookieStore;
    }

    public StateFlow<String> getUserAgentFlow() {
        return userAgentFlow;
    }

    public String defaultUserAgentProvider() {
        return userAgent.getValue();
    }

    public OkHttpClient getClient() {
        OkHttpClient current = client;
        if (current == null) {
            synchronized (this) {
                current = client;
                if (current == null) {
                    current = buildClient();
                    client = current;
                }
            }
        }
        return current;
    }

    public OkHttpClient getCloudflareClient() {
        return getClient();
    }

    /** Keeps the Kotlin synthetic accessor that the installed class exposes. */
    public static void getCloudflareClient$annotations() {}

    private OkHttpClient buildClient() {
        OkHttpClient.Builder builder = new OkHttpClient.Builder()
                .cookieJar(new PersistentCookieJar(cookieStore))
                .connectTimeout(30, TimeUnit.SECONDS)
                .readTimeout(30, TimeUnit.SECONDS)
                .callTimeout(2, TimeUnit.MINUTES)
                .cache(networkCache())
                .addInterceptor(new UncaughtExceptionInterceptor())
                .addInterceptor(new UserAgentInterceptor(new Function0<String>() {
                    @Override
                    public String invoke() {
                        return defaultUserAgentProvider();
                    }
                }));

        HttpLoggingInterceptor logging = new HttpLoggingInterceptor(new NetworkLogger());
        logging.setLevel(HttpLoggingInterceptor.Level.BASIC);
        builder.addNetworkInterceptor(logging);

        if (dohProvider != EngineNetwork.DOH_DISABLED) {
            builder.dns(EngineNetwork.dns(builder.build(), dohProvider));
        }

        builder.addInterceptor(new CloudflareInterceptor(new Function1<String, Unit>() {
            @Override
            public Unit invoke(String value) {
                userAgent.setValue(value);
                return Unit.INSTANCE;
            }
        }));
        return builder.build();
    }

    private static Cache networkCache() {
        try {
            return new Cache(
                    Files.createTempDirectory("tachidesk_network_cache").toFile(),
                    5L * 1024L * 1024L);
        } catch (IOException error) {
            throw new IllegalStateException("cannot create the network cache", error);
        }
    }

    private static File defaultRoot(Context context) {
        File files = context.getFilesDir();
        File root = files == null ? null : files.getParentFile();
        if (root == null) {
            File cache = context.getCacheDir();
            root = cache == null ? null : cache.getParentFile();
        }
        return root == null ? new File(".") : root;
    }

    /** The installed class logs through kotlinlogging; keep the same sink and level. */
    private static final class NetworkLogger implements HttpLoggingInterceptor.Logger {
        private final KLogger logger = KotlinLogging.INSTANCE.logger(new Function0<Unit>() {
            @Override
            public Unit invoke() {
                return Unit.INSTANCE;
            }
        });

        @Override
        public void log(String message) {
            logger.debug(new Function0<Object>() {
                @Override
                public Object invoke() {
                    return message;
                }
            });
        }
    }
}
