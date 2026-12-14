package eu.kanade.tachiyomi.network.interceptor;

import java.io.IOException;

/**
 * A Cloudflare check stopped a request. The message is the request URL, so the app can open that
 * page in the system WebView and take the cookie the check sets.
 *
 * <p>The class name is the marker the app looks for. Its message holds only the URL, because the
 * engine error string starts with the class name.
 */
public final class CloudflareChallengeException extends IOException {
    /** The page the check blocked. */
    public final String url;
    /** The HTTP status of the challenge page. */
    public final int code;

    public CloudflareChallengeException(String url, int code) {
        super(url);
        this.url = url;
        this.code = code;
    }
}
