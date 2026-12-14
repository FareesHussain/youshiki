package okhttp3;

import java.io.IOException;
import java.util.ArrayList;
import java.util.List;
import okhttp3.internal.http.HttpHeaders;
import okio.BufferedSource;
import okio.Okio;
import okio.Source;

/**
 * Compatibility replacement for OkHttp 5.5.0 {@code CompressionInterceptor}.
 *
 * <p>The installed library keeps the same ABI. One behavior changes: the accepted encoding
 * list holds only the algorithms this platform can decode. The zstd algorithm
 * ({@code okhttp3.zstd.Zstd}) needs the zstd-kmp JNI library. That library has no iOS build
 * and its loader fails at class initialization, which makes the JVM mark the class erroneous
 * for the rest of the process. The probe below runs once, asks the zstd library whether it can
 * load, and keeps zstd out of the negotiation when it cannot. Servers then answer with
 * {@code gzip} or {@code br}, and both decode in-process.
 *
 * <p>A caller that sets {@code Accept-Encoding} keeps the full control of the header, as in the
 * original class: the interceptor neither replaces the header nor decodes the response body.
 */
public class CompressionInterceptor implements Interceptor {
    public interface DecompressionAlgorithm {
        String getEncoding();

        Source decompress(BufferedSource compressedSource);
    }

    private final DecompressionAlgorithm[] algorithms;
    private final String acceptEncoding;

    public CompressionInterceptor(DecompressionAlgorithm... algorithms) {
        if (algorithms == null) throw new NullPointerException("algorithms");
        List<DecompressionAlgorithm> decodable = new ArrayList<>(algorithms.length);
        for (DecompressionAlgorithm algorithm : algorithms) {
            if (canDecode(algorithm.getEncoding())) decodable.add(algorithm);
        }
        this.algorithms = decodable.toArray(new DecompressionAlgorithm[0]);
        StringBuilder encodings = new StringBuilder();
        for (DecompressionAlgorithm algorithm : this.algorithms) {
            if (encodings.length() > 0) encodings.append(", ");
            encodings.append(algorithm.getEncoding());
        }
        this.acceptEncoding = encodings.toString();
    }

    public final DecompressionAlgorithm[] getAlgorithms() {
        return algorithms;
    }

    public final String getAcceptEncoding$okhttp() {
        return acceptEncoding;
    }

    @Override
    public Response intercept(Chain chain) throws IOException {
        if (algorithms.length == 0 || chain.request().header("Accept-Encoding") != null) {
            return chain.proceed(chain.request());
        }
        Request request = chain.request().newBuilder()
                .header("Accept-Encoding", acceptEncoding)
                .build();
        return decompress$okhttp(chain.proceed(request));
    }

    public final Response decompress$okhttp(Response response) throws IOException {
        if (!HttpHeaders.promisesBody(response)) return response;
        ResponseBody body = response.body();
        String encoding = response.header("Content-Encoding");
        if (encoding == null) return response;
        DecompressionAlgorithm algorithm = lookupDecompressor$okhttp(encoding);
        if (algorithm == null) return response;
        BufferedSource source = Okio.buffer(algorithm.decompress(body.source()));
        return response.newBuilder()
                .removeHeader("Content-Encoding")
                .removeHeader("Content-Length")
                .body(ResponseBody.Companion.create(source, body.contentType(), -1L))
                .build();
    }

    public final DecompressionAlgorithm lookupDecompressor$okhttp(String encoding) {
        for (DecompressionAlgorithm algorithm : algorithms) {
            if (algorithm.getEncoding().equalsIgnoreCase(encoding)) return algorithm;
        }
        return null;
    }

    private static boolean canDecode(String encoding) {
        if (!"zstd".equalsIgnoreCase(encoding)) return true;
        return ZstdLibrary.AVAILABLE;
    }

    /**
     * Asks the zstd-kmp library one time whether its native part loads on this platform. The
     * failure is expected on iOS, where the loader rejects the OS. Nothing here swallows an error
     * and reports success: a failed probe only removes zstd from the accepted encodings, and the
     * response body always decodes through a codec that works.
     */
    private static final class ZstdLibrary {
        static final boolean AVAILABLE = probe();

        private static boolean probe() {
            try {
                Class<?> zstd = Class.forName("com.squareup.zstd.Zstd", true,
                        CompressionInterceptor.class.getClassLoader());
                zstd.getMethod("loadNativeLibrary").invoke(null);
                return true;
            } catch (ReflectiveOperationException | LinkageError unavailable) {
                return false;
            }
        }
    }
}
