package eu.kanade.tachiyomi.network.interceptor;

import java.io.IOException;
import java.util.List;
import okhttp3.Interceptor;
import okhttp3.Request;
import okhttp3.Response;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;

/**
 * Compatibility replacement for the Suwayomi {@code CloudflareInterceptor} in the source-api jar.
 *
 * <p>The installed class resolves a Cloudflare check with a WebView and a FlareSolverr fallback,
 * and reads both from the server configuration. On this platform the server configuration has no
 * usable root, so the class fails its initialization and every request through it dies with
 * {@code Could not initialize class ... GlobalConfigManager}. The app also has no WebView, so the
 * original behavior cannot run here at all.
 *
 * <p>This replacement keeps the public ABI (constructor, {@code intercept}, the
 * {@code Companion.getCOOKIE_NAMES()} accessor) and changes one behavior: a response that a
 * Cloudflare front end refuses (HTTP 403 or 503 from a {@code cloudflare} server, or a
 * {@code cf-mitigated: challenge} header) becomes a {@link CloudflareChallengeException} that
 * names the page. The app shows how to solve the check: it opens that page in the system WebView
 * and writes the cookie the check sets into this jar. The engine never fakes a solved challenge.
 */
public final class CloudflareInterceptor implements Interceptor {
    /** The cookie names the original class exposes through its companion. */
    public static final class Companion {
        private static final List<String> COOKIE_NAMES = List.of(
                "cf_clearance", "__cfduid", "__cf_bm", "cf_chl_2", "cf_chl_prog", "cf_chl_seq",
                "cf_chl_cc", "cf_chl_rc_i", "cf_chl_rc_ni", "cf_chl_rc_m");

        private Companion() {}

        public List<String> getCOOKIE_NAMES() {
            return COOKIE_NAMES;
        }
    }

    public static final Companion Companion = new Companion();

    private final Function1<? super String, Unit> setUserAgent;

    public CloudflareInterceptor(Function1<? super String, Unit> setUserAgent) {
        if (setUserAgent == null) throw new NullPointerException("setUserAgent");
        this.setUserAgent = setUserAgent;
    }

    @Override
    public Response intercept(Chain chain) throws IOException {
        Request request = chain.request();
        Response response = chain.proceed(request);
        if (!isChallenge(response)) return response;
        int code = response.code();
        String url = request.url().toString();
        response.close();
        throw new CloudflareChallengeException(url, code);
    }

    private static boolean isChallenge(Response response) {
        String server = response.header("Server");
        boolean cloudflare = server != null && server.toLowerCase().contains("cloudflare");
        String mitigated = response.header("cf-mitigated");
        if (mitigated != null && mitigated.toLowerCase().contains("challenge")) return true;
        if (!cloudflare) return false;
        return response.code() == 403 || response.code() == 503;
    }

    /** Unused by this implementation; kept so a caller that sets a user agent still compiles. */
    public Function1<? super String, Unit> getSetUserAgent() {
        return setUserAgent;
    }
}
