package android.webkit;

import java.net.HttpCookie;
import java.net.URI;
import java.util.List;

/**
 * Minimal in-memory WebKit cookie bridge for extension code.
 *
 * <p>Suwayomi's stock CookieManagerImpl pulls in WebView and java.awt. Extensions
 * only need the cookie jar, not rendering. This class keeps the standard static
 * API and stores cookies with java.net.CookieManager.</p>
 */
public class CookieManager {
    private static final CookieManager INSTANCE = new CookieManager();
    private final java.net.CookieManager handler =
            new java.net.CookieManager(null, java.net.CookiePolicy.ACCEPT_ALL);
    private boolean acceptCookie = true;

    public static CookieManager getInstance() {
        return INSTANCE;
    }

    public void setAcceptCookie(boolean accept) {
        this.acceptCookie = accept;
    }

    public boolean acceptCookie() {
        return acceptCookie;
    }

    public void setCookie(String url, String value) {
        if (!acceptCookie || url == null || value == null) return;
        try {
            HttpCookie cookie = HttpCookie.parse(value).get(0);
            if (cookie.getDomain() == null) cookie.setDomain(URI.create(url).getHost());
            if (cookie.getPath() == null) cookie.setPath("/");
            handler.getCookieStore().add(URI.create(url), cookie);
        } catch (RuntimeException ignored) {
            // Bad cookies must not break a source request.
        }
    }

    public String getCookie(String url) {
        if (!acceptCookie || url == null) return null;
        try {
            List<HttpCookie> cookies = handler.getCookieStore().get(URI.create(url));
            if (cookies.isEmpty()) return null;
            StringBuilder out = new StringBuilder();
            for (HttpCookie cookie : cookies) {
                if (out.length() > 0) out.append("; ");
                out.append(cookie.getName()).append('=').append(cookie.getValue());
            }
            return out.toString();
        } catch (RuntimeException error) {
            return null;
        }
    }

    public void removeAllCookie() {
        handler.getCookieStore().removeAll();
    }

    public void removeSessionCookie() {
        for (URI uri : handler.getCookieStore().getURIs()) {
            for (HttpCookie cookie : handler.getCookieStore().get(uri)) {
                if (cookie.getMaxAge() == -1) handler.getCookieStore().remove(uri, cookie);
            }
        }
    }

    public void removeExpiredCookie() {
        for (URI uri : handler.getCookieStore().getURIs()) {
            for (HttpCookie cookie : handler.getCookieStore().get(uri)) {
                if (cookie.hasExpired()) handler.getCookieStore().remove(uri, cookie);
            }
        }
    }

    public boolean hasCookies() {
        return !handler.getCookieStore().getCookies().isEmpty();
    }

    public void flush() {
        // In-memory jar. Persistent cookies are the engine's job.
    }
}
