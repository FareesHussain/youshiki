package app.youshiki;

import android.content.SharedPreferences;
import android.widget.EditText;
import androidx.preference.CheckBoxPreference;
import androidx.preference.EditTextPreference;
import androidx.preference.ListPreference;
import androidx.preference.MultiSelectListPreference;
import androidx.preference.Preference;
import androidx.preference.PreferenceScreen;
import androidx.preference.SwitchPreferenceCompat;
import androidx.preference.TwoStatePreference;
import eu.kanade.tachiyomi.source.ConfigurableSource;
import eu.kanade.tachiyomi.source.Source;
import eu.kanade.tachiyomi.source.model.Filter;
import eu.kanade.tachiyomi.source.model.FilterList;
import eu.kanade.tachiyomi.source.model.MangasPage;
import eu.kanade.tachiyomi.source.model.Page;
import eu.kanade.tachiyomi.source.model.SChapter;
import eu.kanade.tachiyomi.source.model.SChapterImpl;
import eu.kanade.tachiyomi.source.model.SManga;
import eu.kanade.tachiyomi.source.model.SMangaImpl;
import eu.kanade.tachiyomi.source.model.SMangaUpdate;
import eu.kanade.tachiyomi.source.online.HttpSource;
import kotlinx.coroutines.BuildersKt;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonArray;
import kotlinx.serialization.json.JsonElement;
import kotlinx.serialization.json.JsonNull;
import kotlinx.serialization.json.JsonObject;
import kotlinx.serialization.json.JsonPrimitive;
import okhttp3.HttpUrl;
import okhttp3.MediaType;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.ResponseBody;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.locks.Lock;
import java.util.concurrent.locks.ReentrantReadWriteLock;

/**
 * JNI-facing engine facade. Every method is static, takes Strings, returns one JSON object,
 * and never lets an exception cross the JNI boundary.
 */
public final class Engine {
    private static final String PROBE_SIGNER =
            "9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2";
    private static final String PROBE_APK = "tachiyomi-all.webtoons-v1.6.2.apk";
    private static final String PROBE_IMAGE_SHA =
            "1889d8ab88c1a21a1ef83e31f3a03386559084631f2c80f95ada8e8892a6fe01";
    private static final Json JSON = Json.Default;
    /** Same ceiling as YoushikiPolicy.maximumImageBytes. */
    private static final long MAX_IMAGE_BYTES = 32L * 1024L * 1024L;
    private static final int MAX_SERVER_JSON_BYTES = 1024 * 1024;
    private static final String KEY_SEPARATOR = "\u001F";

    private static Path currentWork;
    private static EngineSupport.Prepared runtime;
    private static final Map<String, EngineSupport.Loaded> LOADED = new LinkedHashMap<>();
    /** Write lock changes the work root or closes a loader. Image ops hold the read lock. */
    private static final ReentrantReadWriteLock LIFECYCLE = new ReentrantReadWriteLock();

    private Engine() {}

    public static String archive(String operation, String path, String argument, String workRoot) {
        return EngineArchives.dispatch(operation, path, argument, workRoot);
    }

    public static String configureNetwork(String workDirectory, String json) {
        return EngineNetwork.configure(workDirectory, json);
    }

    public static String networkConfig(String workDirectory) {
        return EngineNetwork.read(workDirectory);
    }

    /**
     * Cold initialization for typed callers. Creates the owned directories, starts the
     * extension runtime, and makes every later product call usable without Browse.
     */
    public static synchronized String prepare(String workDirectory) {
        Lock write = LIFECYCLE.writeLock();
        write.lock();
        try {
            Path work = requireWork(workDirectory);
            Files.createDirectories(work.resolve("Covers"));
            Files.createDirectories(work.resolve("Downloads"));
            Map<String, Object> out = ok();
            out.put("ready", runtime != null && currentWork != null);
            out.put("extensions", "Extensions");
            out.put("pages", "Pages");
            out.put("covers", "Covers");
            out.put("downloads", "Downloads");
            out.put("runtime", "Runtime");
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        } finally {
            write.unlock();
        }
    }

    public static synchronized String install(String apkPath, String workDirectory, String expectedSigner) {
        Lock write = LIFECYCLE.writeLock();
        write.lock();
        Path candidateDirectory = null;
        EngineSupport.Loaded candidateLoader = null;
        boolean published = false;
        try {
            if (apkPath == null || workDirectory == null) {
                return error(new IllegalArgumentException("apkPath and workDirectory are required"));
            }
            Path apk = Paths.get(apkPath);
            Path work = Paths.get(workDirectory);
            ensureRuntime(work);
            EngineSupport.Inspect inspect = EngineSupport.inspect(apk, expectedSigner);
            requireTrusted(work, inspect.packageName, inspect.signerSha256);
            requireContentAllowed(work, inspect.contentWarning);
            List<Installed> index = readIndex(work);
            Installed previous = null;
            for (Installed old : index) {
                if (!old.packageName.equals(inspect.packageName)) {
                    continue;
                }
                if (!old.signer.equalsIgnoreCase(inspect.signerSha256)) {
                    throw new SecurityException("package " + inspect.packageName
                            + " is already installed with a different signer");
                }
                previous = old;
            }
            if (previous != null && inspect.versionCode < previous.versionCode) {
                throw new IllegalStateException("extension downgrade rejected: " + inspect.packageName
                        + " is installed at " + previous.versionCode
                        + ", requested " + inspect.versionCode);
            }
            Path directory = work.resolve("Extensions")
                    .resolve(inspect.packageName)
                    .resolve(Long.toString(inspect.versionCode));
            Files.createDirectories(directory);
            candidateDirectory = Files.createTempDirectory(directory, "install-");
            Path jar = candidateDirectory.resolve("extension.jar");
            Path apkCopy = candidateDirectory.resolve("extension.apk");
            // ponytail: An immutable candidate keeps the old files usable until index publication.
            EngineSupport.ConvertResult converted = EngineSupport.convert(inspect, jar);
            Files.copy(apk, apkCopy);
            candidateLoader = EngineSupport.load(jar, inspect.factory, inspect.packageName);
            List<SourceInfo> sources = sourceInfo(candidateLoader.sources);

            Installed entry = new Installed();
            entry.packageName = inspect.packageName;
            entry.versionName = inspect.versionName;
            entry.versionCode = inspect.versionCode;
            entry.libVersion = inspect.libVersion;
            entry.signer = inspect.signerSha256;
            entry.contentWarning = inspect.contentWarning;
            entry.factory = inspect.factory;
            entry.apkSha256 = inspect.sha256;
            entry.apkPath = work.relativize(apkCopy).toString();
            entry.jarPath = work.relativize(jar).toString();
            entry.sources = sources;
            entry.dexClasses = converted.dexClasses;
            entry.repair = converted.repair;

            List<Installed> next = new ArrayList<>();
            for (Installed old : index) {
                if (!old.packageName.equals(entry.packageName)) {
                    next.add(old);
                }
            }
            next.add(entry);
            writeIndex(work, next);
            published = true;
            EngineSupport.Loaded replaced = previous == null ? null
                    : LOADED.remove(cacheKey(previous.packageName, previous.versionCode));
            LOADED.put(cacheKey(entry.packageName, entry.versionCode), candidateLoader);
            if (replaced != null) {
                try {
                    replaced.close();
                } catch (IOException ignored) {
                    // The committed candidate does not need the old loader.
                }
            }

            Map<String, Object> out = ok();
            out.put("package", entry.packageName);
            out.put("versionName", entry.versionName);
            out.put("versionCode", entry.versionCode);
            out.put("libVersion", entry.libVersion);
            out.put("signer", entry.signer);
            out.put("factory", entry.factory);
            out.put("apk", entry.apkPath);
            out.put("jar", entry.jarPath);
            out.put("apkSha256", entry.apkSha256);
            out.put("dexClasses", entry.dexClasses);
            out.put("repair", entry.repair);
            out.put("sources", sourcesJson(entry.sources));
            return toJson(out);
        } catch (Throwable error) {
            if (!published && candidateLoader != null) {
                try {
                    candidateLoader.close();
                } catch (IOException cleanup) {
                    error.addSuppressed(cleanup);
                }
            }
            if (!published && candidateDirectory != null) {
                try {
                    Files.deleteIfExists(candidateDirectory.resolve("extension.jar"));
                    Files.deleteIfExists(candidateDirectory.resolve("extension.apk"));
                    Files.deleteIfExists(candidateDirectory);
                } catch (IOException cleanup) {
                    error.addSuppressed(cleanup);
                }
            }
            return error(error);
        } finally {
            write.unlock();
        }
    }

    public static synchronized String listExtensions(String workDirectory) {
        try {
            Path work = requireWork(workDirectory);
            List<Installed> index = readIndex(work);
            List<Object> list = new ArrayList<>();
            for (Installed entry : index) {
                Map<String, Object> item = new LinkedHashMap<>();
                item.put("package", entry.packageName);
                item.put("versionName", entry.versionName);
                item.put("versionCode", entry.versionCode);
                item.put("libVersion", entry.libVersion);
                item.put("signer", entry.signer);
                item.put("factory", entry.factory);
                item.put("apk", entry.apkPath);
                item.put("jar", entry.jarPath);
                item.put("apkSha256", entry.apkSha256);
                item.put("sources", sourcesJson(entry.sources));
                list.add(item);
            }
            Map<String, Object> out = ok();
            out.put("extensions", list);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String listSources(String workDirectory) {
        try {
            Path work = requireWork(workDirectory);
            ensureRuntime(work);
            List<Object> list = new ArrayList<>();
            List<Object> failures = new ArrayList<>();
            for (Installed entry : readIndex(work)) {
                EngineSupport.Loaded loaded;
                try {
                    loaded = load(work, entry);
                } catch (Throwable error) {
                    failures.add(sourceFailure(entry.packageName, -1, null, error));
                    continue;
                }
                for (int i = 0; i < loaded.sources.size(); i++) {
                    try {
                        list.add(sourceJson(entry.packageName, i,
                                sourceInfo(loaded.sources.get(i)), entry.contentWarning));
                    } catch (Throwable error) {
                        failures.add(sourceFailure(entry.packageName, i,
                                entry.packageName + "#" + i, error));
                    }
                }
            }
            Map<String, Object> out = ok();
            out.put("sources", list);
            out.put("failures", failures);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    private static Map<String, Object> sourceFailure(String packageName, int index,
                                                     String sourceId, Throwable error) {
        Map<String, Object> failure = new LinkedHashMap<>();
        failure.put("package", packageName);
        if (index >= 0) {
            failure.put("index", index);
        }
        if (sourceId != null) {
            failure.put("sourceId", sourceId);
        }
        failure.put("error", describe(error));
        return failure;
    }

    public static synchronized String popular(String sourceId, String page) {
        return cataloguePage(sourceId, page, true);
    }

    public static synchronized String latest(String sourceId, String page) {
        return cataloguePage(sourceId, page, false);
    }

    private static String cataloguePage(String sourceId, String page, boolean popular) {
        try {
            Resolved resolved = resolve(sourceId);
            int pageNumber = pageNumber(page);
            MangasPage result = (MangasPage) BuildersKt.runBlocking(
                    kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> popular
                            ? resolved.source.getPopularManga(
                                    pageNumber, (kotlin.coroutines.Continuation) continuation)
                            : resolved.source.getLatestUpdates(
                                    pageNumber, (kotlin.coroutines.Continuation) continuation));
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("page", pageNumber);
            out.put("hasNextPage", result.getHasNextPage());
            out.put("mangas", mangasJson(resolved.source, result));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String filters(String sourceId) {
        try {
            Resolved resolved = resolve(sourceId);
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("filters", filterNodes(resolved.source.getFilterList()));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String search(String sourceId, String query, String page, String filtersJson) {
        try {
            Resolved resolved = resolve(sourceId);
            int pageNumber = pageNumber(page);
            FilterList filters = resolved.source.getFilterList();
            if (filters == null) filters = new FilterList();
            boolean filtersApplied = false;
            if (filtersJson != null && !filtersJson.isBlank()) {
                filtersApplied = applyFilterJson(filters, filtersJson);
            }
            String textQuery = query == null ? "" : query;
            final int searchPage = pageNumber;
            final FilterList searchFilters = filters;
            MangasPage result = (MangasPage) BuildersKt.runBlocking(
                    kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> resolved.source.getSearchManga(
                            searchPage, textQuery, searchFilters, (kotlin.coroutines.Continuation) continuation));
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("query", textQuery);
            out.put("page", pageNumber);
            out.put("hasNextPage", result.getHasNextPage());
            out.put("filters", filtersApplied ? "applied" : "source-default");
            out.put("mangas", mangasJson(resolved.source, result));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String details(String sourceId, String mangaUrl) {
        try {
            Resolved resolved = resolve(sourceId);
            SManga manga = manga(resolved.source, mangaUrl);
            SMangaUpdate update = (SMangaUpdate) BuildersKt.runBlocking(
                    kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> resolved.source.getMangaUpdate(
                            manga, Collections.emptyList(), true, false,
                            (kotlin.coroutines.Continuation) continuation));
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("manga", mangaJson(resolved.source, keepUrl(update.getManga(), mangaUrl)));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String chapters(String sourceId, String mangaUrl) {
        try {
            Resolved resolved = resolve(sourceId);
            SManga manga = manga(resolved.source, mangaUrl);
            SMangaUpdate update = (SMangaUpdate) BuildersKt.runBlocking(
                    kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> resolved.source.getMangaUpdate(
                            manga, Collections.emptyList(), false, true,
                            (kotlin.coroutines.Continuation) continuation));
            List<Object> chapters = new ArrayList<>();
            for (SChapter chapter : update.getChapters()) {
                chapters.add(chapterJson(resolved.source, chapter));
            }
            keepUrl(update.getManga(), mangaUrl);
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("mangaUrl", relative(resolved.source, mangaUrl));
            out.put("chapters", chapters);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    public static synchronized String pages(String sourceId, String chapterUrl) {
        try {
            Resolved resolved = resolve(sourceId);
            SChapter chapter = new SChapterImpl();
            // A chapter JSON keeps the whole identity. Kavita builds the page request from the
            // chapter name and number, so a bare url makes it parse the string "null".
            if (chapterUrl != null && chapterUrl.trim().startsWith("{")) {
                JsonObject object = (JsonObject) JSON.parseToJsonElement(chapterUrl);
                chapter.setUrl(relative(resolved.source, string(object, "url")));
                chapter.setName(string(object, "name"));
                chapter.setScanlator(string(object, "scanlator"));
                chapter.setChapter_number(number(object, "chapterNumber", -1f));
                chapter.setDate_upload(number(object, "dateUpload", 0f).longValue());
            } else {
                chapter.setUrl(relative(resolved.source, chapterUrl));
            }
            List<Page> pages = (List<Page>) BuildersKt.runBlocking(
                    kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> resolved.source.getPageList(
                            chapter, (kotlin.coroutines.Continuation) continuation));
            List<Object> list = new ArrayList<>();
            for (Page page : pages) {
                Map<String, Object> item = new LinkedHashMap<>();
                item.put("index", page.getIndex());
                item.put("pageUrl", pageReference(page));
                item.put("url", page.getUrl() == null ? "" : page.getUrl());
                item.put("imageUrl", page.getImageUrl() == null ? "" : page.getImageUrl());
                list.add(item);
            }
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("chapterUrl", relative(resolved.source, chapterUrl));
            out.put("pages", list);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /**
     * Reads a page image for probe/reader consumers. A cached file is served before any
     * source lookup, so an offline page makes no network call. Safe for parallel callers.
     */
    public static String image(String sourceId, String pageUrl) {
        Lock read = LIFECYCLE.readLock();
        read.lock();
        try {
            Path work = requirePrepared();
            String key = imageKey(sourceId, pageUrl);
            Path directory = work.resolve("Pages");
            Path target = directory.resolve(key + ".img");
            ImageFile cached = cachedImage(target);
            if (cached != null) {
                return imageJson(sourceId, work, target, cached);
            }
            HttpSource source = httpSource(resolve(sourceId).source);
            ImageFile fetched = fetchImage(source, page(pageUrl), directory, target);
            return imageJson(sourceId, work, target, fetched);
        } catch (Throwable error) {
            return error(error);
        } finally {
            read.unlock();
        }
    }

    /**
     * Reads a cover through the extension's own client and headers. Same bounded writer and
     * URL-derived cache key as a page. Safe for parallel callers.
     *
     * A cover is an absolute CDN URL, so it is fetched directly. `HttpSource.getImage(Page)`
     * cannot be used here: some extensions (MangaDex 1.6) read a page metadata tuple from
     * `Page.url` inside `imageRequest`, and a cover has no tuple. That call throws before the
     * network request, which left every MangaDex cover blank.
     */
    public static String cover(String sourceId, String url) {
        Lock read = LIFECYCLE.readLock();
        read.lock();
        try {
            Path work = requirePrepared();
            String key = imageKey(sourceId, url);
            Path directory = work.resolve("Covers");
            Path target = directory.resolve(key + ".img");
            ImageFile cached = cachedImage(target);
            if (cached != null) {
                return imageJson(sourceId, work, target, cached);
            }
            HttpSource source = httpSource(resolve(sourceId).source);
            String absolute = absoluteUrl(source, url);
            ImageFile fetched = fetchCover(source, absolute, directory, target);
            return imageJson(sourceId, work, target, fetched);
        } catch (Throwable error) {
            return error(error);
        } finally {
            read.unlock();
        }
    }

    /**
     * Downloads one page image to a caller-relative path under &lt;work&gt;/Downloads.
     * This path is durable user data, not the purgeable page cache. Safe for parallel callers.
     */
    public static String imageTo(String sourceId, String pageUrl, String relativePath) {
        Lock read = LIFECYCLE.readLock();
        read.lock();
        try {
            Path work = requirePrepared();
            String requested = relativePath == null ? "" : relativePath.trim();
            if (requested.isEmpty()) {
                throw new IllegalArgumentException("relativePath is required");
            }
            Path relative;
            try {
                relative = Paths.get(requested);
            } catch (RuntimeException error) {
                throw new IllegalArgumentException("relativePath is not a valid path: " + requested,
                        error);
            }
            if (relative.isAbsolute()) {
                throw new IllegalArgumentException("relativePath must be relative to Downloads: "
                        + requested);
            }
            Path downloads = work.resolve("Downloads").toAbsolutePath().normalize();
            Path target = downloads.resolve(relative).normalize();
            if (target.equals(downloads) || !target.startsWith(downloads)) {
                throw new IllegalArgumentException("relativePath escapes Downloads: " + requested);
            }
            Path directory = target.getParent();
            if (directory == null) {
                throw new IllegalArgumentException("relativePath has no parent directory");
            }
            HttpSource source = httpSource(resolve(sourceId).source);
            ImageFile fetched = fetchImage(source, page(pageUrl), directory, target);
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("path", workPath(work, target));
            out.put("contentType", fetched.contentType());
            out.put("bytes", fetched.bytes());
            out.put("sha256", fetched.sha256());
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        } finally {
            read.unlock();
        }
    }

    private record ImageFile(long bytes, String sha256, String contentType) {}

    private static Path requirePrepared() {
        Path work = currentWork;
        if (work == null || runtime == null) {
            throw new IllegalStateException(
                    "engine is not prepared; call prepare(workDirectory) first");
        }
        return work;
    }

    private static HttpSource httpSource(Source source) {
        if (!(source instanceof HttpSource http)) {
            throw new IllegalStateException("source does not expose HTTP images");
        }
        return http;
    }

    private static String imageKey(String sourceId, String url) {
        if (sourceId == null || sourceId.isBlank()) {
            throw new IllegalArgumentException("sourceId is required");
        }
        if (url == null || url.isBlank()) {
            throw new IllegalArgumentException("image url is required");
        }
        try {
            return EngineSupport.sha256Hex(
                    (sourceId + KEY_SEPARATOR + url).getBytes(StandardCharsets.UTF_8));
        } catch (Exception error) {
            throw new IllegalStateException("could not build the image cache key", error);
        }
    }

    private static String absoluteUrl(Source source, String url) {
        if (url.startsWith("http://") || url.startsWith("https://")) {
            return url;
        }
        if (url.startsWith("//")) {
            if (source instanceof HttpSource http) {
                String base = http.getBaseUrl();
                if (base != null && base.startsWith("http://")) {
                    return "http:" + url;
                }
            }
            return "https:" + url;
        }
        if (source instanceof HttpSource http) {
            String base = http.getBaseUrl();
            if (base != null && !base.isEmpty()) {
                boolean baseSlash = base.endsWith("/");
                boolean urlSlash = url.startsWith("/");
                if (baseSlash && urlSlash) {
                    return base.substring(0, base.length() - 1) + url;
                }
                if (!baseSlash && !urlSlash) {
                    return base + "/" + url;
                }
                return base + url;
            }
        }
        return url;
    }

    private static ImageFile cachedImage(Path target) {
        if (!Files.isRegularFile(target)) {
            return null;
        }
        try {
            long size = Files.size(target);
            if (size < 12 || size > MAX_IMAGE_BYTES) {
                Files.deleteIfExists(target);
                return null;
            }
            byte[] head = new byte[12];
            int length;
            try (InputStream in = Files.newInputStream(target)) {
                length = readAtMost(in, head);
            }
            if (!isImage(head, length)) {
                Files.deleteIfExists(target);
                return null;
            }
            return new ImageFile(size, sha256File(target), imageMime(head, length));
        } catch (Exception error) {
            return null;
        }
    }

    /**
     * Streams one image response to a private temp file in the target directory, hashes as it
     * writes, enforces the byte ceiling and image magic, then publishes with one rename.
     */
    private static ImageFile fetchImage(HttpSource source, Page page, Path directory, Path target)
            throws Exception {
        Response response = (Response) BuildersKt.runBlocking(
                kotlin.coroutines.EmptyCoroutineContext.INSTANCE,
                (scope, continuation) -> source.getImage(
                        page, (kotlin.coroutines.Continuation) continuation));
        return storeImage(response, directory, target);
    }

    /**
     * A direct GET through the extension's client and headers. Used for covers, which are
     * absolute CDN URLs and carry no page metadata tuple.
     */
    private static ImageFile fetchCover(HttpSource source, String url, Path directory, Path target)
            throws Exception {
        Request request = new Request.Builder()
                .url(url)
                .headers(source.getHeaders())
                .get()
                .build();
        Response response = source.getClient().newCall(request).execute();
        return storeImage(response, directory, target);
    }

    private static ImageFile storeImage(Response response, Path directory, Path target)
            throws Exception {
        try (response) {
            if (!response.isSuccessful()) {
                throw new IllegalStateException("image request failed: HTTP " + response.code());
            }
            ResponseBody body = response.body();
            if (body == null) {
                throw new IllegalStateException("image response has no body");
            }
            long declared = body.contentLength();
            if (declared > MAX_IMAGE_BYTES) {
                throw new IllegalStateException("image body is " + declared
                        + " bytes, above the " + MAX_IMAGE_BYTES + " byte limit");
            }
            Files.createDirectories(directory);
            Path temp = Files.createTempFile(directory, ".image-", ".part");
            boolean published = false;
            try {
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                byte[] head = new byte[12];
                int headLength = 0;
                long total = 0;
                byte[] buffer = new byte[16 * 1024];
                try (InputStream in = body.byteStream();
                     OutputStream out = Files.newOutputStream(temp, StandardOpenOption.WRITE)) {
                    int count;
                    while ((count = in.read(buffer)) != -1) {
                        total += count;
                        if (total > MAX_IMAGE_BYTES) {
                            throw new IllegalStateException("image body is above the "
                                    + MAX_IMAGE_BYTES + " byte limit");
                        }
                        int copy = Math.min(count, head.length - headLength);
                        if (copy > 0) {
                            System.arraycopy(buffer, 0, head, headLength, copy);
                            headLength += copy;
                            if (headLength == head.length && !isImage(head, headLength)) {
                                throw new IllegalStateException(
                                        "image body is not JPEG/PNG/GIF/WebP");
                            }
                        }
                        digest.update(buffer, 0, count);
                        out.write(buffer, 0, count);
                    }
                }
                if (total < 12) {
                    throw new IllegalStateException("image body is too small: " + total + " bytes");
                }
                if (!isImage(head, headLength)) {
                    throw new IllegalStateException("image body is not JPEG/PNG/GIF/WebP");
                }
                try (FileChannel channel = FileChannel.open(temp, StandardOpenOption.WRITE)) {
                    channel.force(true);
                }
                move(temp, target);
                published = true;
                String contentType = responseContentType(response, head, headLength);
                return new ImageFile(total,
                        java.util.HexFormat.of().formatHex(digest.digest()), contentType);
            } finally {
                if (!published) {
                    try {
                        Files.deleteIfExists(temp);
                    } catch (IOException ignored) {
                    }
                }
            }
        }
    }

    private static int readAtMost(InputStream in, byte[] buffer) throws IOException {
        int total = 0;
        while (total < buffer.length) {
            int count = in.read(buffer, total, buffer.length - total);
            if (count == -1) break;
            total += count;
        }
        return total;
    }

    private static boolean isImage(byte[] head, int length) {
        if (length >= 3 && (head[0] & 0xFF) == 0xFF && (head[1] & 0xFF) == 0xD8
                && (head[2] & 0xFF) == 0xFF) {
            return true;
        }
        if (length >= 8 && (head[0] & 0xFF) == 0x89 && head[1] == 'P' && head[2] == 'N'
                && head[3] == 'G' && (head[4] & 0xFF) == 0x0D && (head[5] & 0xFF) == 0x0A
                && (head[6] & 0xFF) == 0x1A && (head[7] & 0xFF) == 0x0A) {
            return true;
        }
        if (length >= 6 && head[0] == 'G' && head[1] == 'I' && head[2] == 'F'
                && head[3] == '8' && (head[4] == '7' || head[4] == '9') && head[5] == 'a') {
            return true;
        }
        return length >= 12 && head[0] == 'R' && head[1] == 'I' && head[2] == 'F'
                && head[3] == 'F' && head[8] == 'W' && head[9] == 'E' && head[10] == 'B'
                && head[11] == 'P';
    }

    private static String imageMime(byte[] head, int length) {
        if (length >= 3 && (head[0] & 0xFF) == 0xFF && (head[1] & 0xFF) == 0xD8) {
            return "image/jpeg";
        }
        if (length >= 4 && (head[0] & 0xFF) == 0x89 && head[1] == 'P') {
            return "image/png";
        }
        if (length >= 3 && head[0] == 'G' && head[1] == 'I') {
            return "image/gif";
        }
        return "image/webp";
    }

    private static String responseContentType(Response response, byte[] head, int length) {
        String header = response.header("Content-Type");
        if (header != null) {
            int separator = header.indexOf(';');
            String base = (separator < 0 ? header : header.substring(0, separator))
                    .trim().toLowerCase(Locale.ROOT);
            if (base.startsWith("image/") && base.length() <= 64) {
                return base;
            }
        }
        return imageMime(head, length);
    }

    private static String sha256File(Path file) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        byte[] buffer = new byte[16 * 1024];
        try (InputStream in = Files.newInputStream(file)) {
            int count;
            while ((count = in.read(buffer)) != -1) {
                digest.update(buffer, 0, count);
            }
        }
        return java.util.HexFormat.of().formatHex(digest.digest());
    }

    private static String workPath(Path work, Path target) {
        return work.toAbsolutePath().normalize().relativize(target.toAbsolutePath().normalize())
                .toString().replace(File.separatorChar, '/');
    }

    private static String imageJson(String sourceId, Path work, Path target, ImageFile file) {
        Map<String, Object> out = ok();
        out.put("sourceId", sourceId);
        out.put("path", workPath(work, target));
        out.put("contentType", file.contentType());
        out.put("bytes", file.bytes());
        out.put("sha256", file.sha256());
        return toJson(out);
    }

    /** Enhanced trackers use the source client, including its real authentication and cookies. */
    public static String sourceRequest(String sourceId, String method, String url, String body) {
        Lock read = LIFECYCLE.readLock();
        read.lock();
        try {
            Resolved resolved = resolve(sourceId);
            if (!(resolved.source instanceof HttpSource source)) {
                throw new IllegalArgumentException("The source has no HTTP client");
            }
            return toJson(sourceRequest(source, method, url, body));
        } catch (Throwable error) {
            return error(error);
        } finally {
            read.unlock();
        }
    }

    static Map<String, Object> sourceRequest(HttpSource source, String method, String url, String body)
            throws IOException {
        HttpUrl base = HttpUrl.get(source.getBaseUrl());
        HttpUrl target = HttpUrl.get(url);
        if (!base.scheme().equals(target.scheme()) || !base.host().equals(target.host())
                || base.port() != target.port() || !target.username().isEmpty()
                || !target.password().isEmpty() || target.fragment() != null) {
            throw new IllegalArgumentException("The tracker URL must use the source server origin");
        }
        if (!Set.of("GET", "POST", "PUT").contains(method)) {
            throw new IllegalArgumentException("Unsupported source request method");
        }
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        if (bytes.length > MAX_SERVER_JSON_BYTES || (method.equals("GET") && bytes.length != 0)) {
            throw new IllegalArgumentException("Invalid source request body");
        }
        Request request = new Request.Builder().url(target).headers(source.getHeaders())
                .header("Accept", "application/json")
                .method(method, method.equals("GET") ? null
                        : RequestBody.create(bytes, MediaType.get("application/json; charset=utf-8")))
                .build();
        // ponytail: Refuse redirects to keep source credentials on this origin. Use the final server URL.
        var client = source.getClient().newBuilder().followRedirects(false).followSslRedirects(false).build();
        try (Response response = client.newCall(request).execute()) {
            Map<String, Object> out = ok();
            out.put("status", response.code());
            ResponseBody responseBody = response.body();
            String text = "";
            if (responseBody != null) {
                long declared = responseBody.contentLength();
                if (declared > MAX_SERVER_JSON_BYTES) {
                    throw new IOException("The server JSON exceeds the 1 MiB limit. Use a smaller server query.");
                }
                try (InputStream input = responseBody.byteStream();
                     ByteArrayOutputStream output = new ByteArrayOutputStream(
                             declared >= 0 ? (int) declared : 8192)) {
                    byte[] buffer = new byte[8192];
                    int count;
                    while ((count = input.read(buffer)) != -1) {
                        if (output.size() + count > MAX_SERVER_JSON_BYTES) {
                            throw new IOException("The server JSON exceeds the 1 MiB limit. Use a smaller server query.");
                        }
                        output.write(buffer, 0, count);
                    }
                    text = output.toString(StandardCharsets.UTF_8);
                }
            }
            out.put("body", text);
            return out;
        }
    }

    /** Lists the source's own preference model. Saves and reads the source SharedPreferences. */
    public static synchronized String preferences(String sourceId) {
        try {
            Resolved resolved = resolve(sourceId);
            PreferenceScreen screen = preferenceScreen(resolved.source);
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("preferences", preferenceItems(resolved.source, screen));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /**
     * Applies typed values to the source's real preference model, calls each change listener,
     * and saves accepted values in the source's SharedPreferences. Body: {"values":{key:value}}.
     */
    public static synchronized String setPreferences(String sourceId, String json) {
        try {
            Resolved resolved = resolve(sourceId);
            if (json == null || json.isBlank()) {
                throw new IllegalArgumentException("preferences JSON is required");
            }
            JsonElement parsed;
            try {
                parsed = JSON.parseToJsonElement(json);
            } catch (Throwable error) {
                throw new IllegalArgumentException("preferences is not valid JSON: "
                        + error.getMessage(), error);
            }
            if (!(parsed instanceof JsonObject object)
                    || !(object.get("values") instanceof JsonObject values)) {
                throw new IllegalArgumentException("preferences must be {\"values\":{...}}");
            }
            PreferenceScreen screen = preferenceScreen(resolved.source);
            Map<String, Preference> byKey = preferenceIndex(screen);
            SharedPreferences store = sourcePreferences(resolved.source);
            List<String> keys = new ArrayList<>();
            List<String> types = new ArrayList<>();
            List<Preference> targets = new ArrayList<>();
            List<Object> newValues = new ArrayList<>();
            for (Map.Entry<String, JsonElement> entry : values.entrySet()) {
                String key = entry.getKey();
                Preference preference = byKey.get(key);
                if (preference == null) {
                    throw new IllegalArgumentException("unknown preference key: " + key);
                }
                String type = preferenceType(preference, key);
                keys.add(key);
                types.add(type);
                targets.add(preference);
                newValues.add(preferenceValue(preference, type, entry.getValue(), key));
            }
            List<Object> applied = new ArrayList<>();
            List<Object> rejected = new ArrayList<>();
            for (int i = 0; i < keys.size(); i++) {
                String key = keys.get(i);
                Preference preference = targets.get(i);
                Object value = newValues.get(i);
                if (!preference.callChangeListener(value)) {
                    rejected.add(key);
                    continue;
                }
                persistPreference(store, types.get(i), key, value);
                applyPreference(preference, types.get(i), value);
                applied.add(key);
            }
            if (!applied.isEmpty()) {
                // An extension can read a preference in its constructor, so the cached sources of
                // this package would keep the old value. Drop them; the next call builds them anew.
                releaseExtension(resolved.installed);
            }
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("applied", applied);
            out.put("rejected", rejected);
            out.put("preferences", preferenceItems(resolved.source, screen));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /** Reads the APK manifest and verified signature. Converts nothing and loads no code. */
    public static synchronized String inspectAPK(String apkPath) {
        try {
            if (apkPath == null || apkPath.isBlank()) {
                throw new IllegalArgumentException("apkPath is required");
            }
            Path apk = Paths.get(apkPath);
            if (!Files.isRegularFile(apk)) {
                throw new IllegalArgumentException("APK not found: " + apk);
            }
            if (Files.size(apk) == 0) {
                throw new IllegalArgumentException("APK is empty: " + apk);
            }
            EngineSupport.Inspect inspect = EngineSupport.describe(apk);
            Map<String, Object> out = ok();
            out.put("package", inspect.packageName);
            out.put("name", inspect.name);
            out.put("versionCode", inspect.versionCode);
            out.put("versionName", inspect.versionName);
            out.put("libraryVersion", inspect.libVersion);
            out.put("signer", inspect.signerSha256);
            out.put("contentWarning", inspect.contentWarning == null ? "" : inspect.contentWarning);
            out.put("apkSha256", inspect.sha256);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /**
     * Removes one extension. The index is written first, then only that package's directory
     * and loaded cache are dropped. A delete failure is reported with registryUpdated:true.
     */
    public static synchronized String removeExtension(String workDirectory, String packageName) {
        Lock write = LIFECYCLE.writeLock();
        write.lock();
        try {
            if (workDirectory == null || workDirectory.isBlank()) {
                throw new IllegalArgumentException("workDirectory is required");
            }
            Path work = Paths.get(workDirectory);
            Files.createDirectories(work.resolve("Extensions"));
            if (packageName == null || packageName.isBlank()) {
                throw new IllegalArgumentException("packageName is required");
            }
            if (!packageName.matches("[A-Za-z0-9._]+")) {
                throw new IllegalArgumentException("invalid extension package name: " + packageName);
            }
            Installed target = null;
            List<Installed> next = new ArrayList<>();
            for (Installed entry : readIndex(work)) {
                if (entry.packageName.equals(packageName)) {
                    target = entry;
                } else {
                    next.add(entry);
                }
            }
            if (target == null) {
                throw new IllegalArgumentException("extension not installed: " + packageName);
            }
            writeIndex(work, next);
            List<String> cacheKeys = new ArrayList<>();
            synchronized (LOADED) {
                for (String key : LOADED.keySet()) {
                    if (key.startsWith(packageName + "#")) cacheKeys.add(key);
                }
                for (String key : cacheKeys) {
                    EngineSupport.Loaded loaded = LOADED.remove(key);
                    if (loaded != null) {
                        try {
                            loaded.close();
                        } catch (IOException ignored) {
                        }
                    }
                }
            }
            Path root = work.resolve("Extensions").toAbsolutePath().normalize();
            Path directory = root.resolve(packageName).normalize();
            if (!directory.startsWith(root) || directory.equals(root)) {
                throw new IllegalStateException(
                        "refusing to delete outside the extension directory: " + directory);
            }
            boolean filesRemoved = EngineSupport.deleteTree(directory);
            Map<String, Object> out = ok();
            out.put("package", packageName);
            out.put("registryUpdated", true);
            out.put("filesRemoved", filesRemoved);
            out.put("path", "Extensions/" + packageName);
            if (!filesRemoved) {
                out.put("ok", false);
                out.put("error", "extension left the registry, but files remain: " + directory);
            }
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        } finally {
            write.unlock();
        }
    }


    /**
     * Clears persisted cookies. Empty sourceId clears all; a source id clears only cookie
     * domains that name its host under cookie domain rules.
     */
    public static synchronized String clearCookies(String sourceId) {
        try {
            if (runtime == null) {
                throw new IllegalStateException(
                        "engine is not prepared; call prepare(workDirectory) first");
            }
            eu.kanade.tachiyomi.network.PersistentCookieStore store =
                    runtime.network.getCookieStore();
            String requested = sourceId == null ? "" : sourceId.trim();
            int cleared = 0;
            if (requested.isEmpty()) {
                // removeAll reports false on this store even when it clears, so count first.
                cleared = store.getStoredCookies().size();
                store.removeAll();
            } else {
                String host = sourceHost(resolve(requested).source);
                if (!host.isEmpty()) {
                    Set<String> seen = new LinkedHashSet<>();
                    for (java.net.HttpCookie cookie : store.getCookies()) {
                        String domain = cookie.getDomain();
                        if (!cookieDomainMatches(host, domain)) {
                            continue;
                        }
                        String identity = domain + "|" + cookie.getName() + "|" + cookie.getPath();
                        if (!seen.add(identity)) {
                            continue;
                        }
                        java.net.URI origin = java.net.URI.create("https://" + host + "/");
                        if (store.remove(origin, cookie)) {
                            cleared++;
                        }
                    }
                }
            }
            Map<String, Object> out = ok();
            out.put("sourceId", requested);
            out.put("cleared", cleared);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /**
     * Adds one browser cookie to the durable jar. The app reads the cookie from the system WebView
     * after the user solves a Cloudflare check, so the source client sends it on the next request.
     * The jar is shared; the cookie domain scopes it, so this needs no source id.
     */
    public static synchronized String putCookie(String url, String name, String value,
                                                String domain, String path, String secure) {
        try {
            if (runtime == null) {
                throw new IllegalStateException(
                        "engine is not prepared; call prepare(workDirectory) first");
            }
            java.net.URI origin = java.net.URI.create(url == null ? "" : url.trim());
            String host = origin.getHost();
            if (host == null || host.isEmpty()) {
                throw new IllegalArgumentException("cookie URL has no host");
            }
            String cookieName = name == null ? "" : name.trim();
            if (cookieName.isEmpty()) {
                throw new IllegalArgumentException("cookie name is empty");
            }
            String cookieDomain = domain == null ? "" : domain.trim();
            if (cookieDomain.startsWith(".")) cookieDomain = cookieDomain.substring(1);
            if (cookieDomain.isEmpty()) cookieDomain = host;
            String cookiePath = path == null ? "" : path.trim();
            if (cookiePath.isEmpty()) cookiePath = "/";
            okhttp3.HttpUrl target = okhttp3.HttpUrl.get(origin);
            // addAll is the store's native path: it inserts an okhttp cookie into the jar the
            // sources send. The java.net conversion path drops a cookie the browser wrote.
            okhttp3.Cookie.Builder builder = new okhttp3.Cookie.Builder()
                    .name(cookieName)
                    .value(value == null ? "" : value)
                    .domain(cookieDomain)
                    .path(cookiePath)
                    .expiresAt(Long.MAX_VALUE);
            if (!("0".equals(secure) || "false".equalsIgnoreCase(secure))) builder.secure();
            okhttp3.Cookie built = builder.build();
            eu.kanade.tachiyomi.network.PersistentCookieStore store =
                    runtime.network.getCookieStore();
            store.addAll(target, java.util.List.of(built));
            boolean stored = false;
            for (java.net.HttpCookie item : store.getCookies()) {
                // The store answers a domain cookie with its leading dot.
                String itemDomain = item.getDomain() == null ? "" : item.getDomain().replaceFirst("^\\.", "");
                if (cookieName.equals(item.getName()) && cookieDomain.equals(itemDomain)) {
                    stored = true;
                    break;
                }
            }
            Map<String, Object> out = ok();
            out.put("name", cookieName);
            out.put("domain", cookieDomain);
            out.put("host", host);
            out.put("stored", stored);
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    /**
     * Deletes one source's durable preference file. This is an explicit typed action:
     * an unknown source or a source with no settings fails instead of reporting success.
     */
    public static synchronized String clearSourcePreferences(String sourceId) {
        try {
            if (runtime == null) {
                throw new IllegalStateException(
                        "engine is not prepared; call prepare(workDirectory) first");
            }
            Resolved resolved = resolve(sourceId);
            if (!(resolved.source instanceof ConfigurableSource)) {
                throw new IllegalArgumentException(
                        "source has no preferences: " + resolved.source.getName());
            }
            String stable = stableId(resolved.source);
            if (stable.isEmpty()) {
                throw new IllegalStateException("source has no stable id: " + sourceId);
            }
            String name = "source_" + stable;
            boolean removed = runtime.clearPreferences(name);
            Map<String, Object> out = ok();
            out.put("sourceId", sourceId);
            out.put("removed", removed);
            out.put("path", "Runtime/" + runtime.preferencesPath(name));
            return toJson(out);
        } catch (Throwable error) {
            return error(error);
        }
    }

    private static String sourceHost(Source source) {
        if (!(source instanceof HttpSource http)) {
            return "";
        }
        String base = http.getBaseUrl();
        if (base == null || base.isBlank()) {
            return "";
        }
        try {
            String host = java.net.URI.create(base).getHost();
            return host == null ? "" : host.toLowerCase(Locale.ROOT);
        } catch (RuntimeException error) {
            return "";
        }
    }

    /** Cookie rules: exact host or a dotted label suffix, never a plain substring. */
    private static boolean cookieDomainMatches(String host, String domain) {
        if (host == null || host.isEmpty() || domain == null || domain.isEmpty()) {
            return false;
        }
        String target = host.toLowerCase(Locale.ROOT);
        String candidate = domain.toLowerCase(Locale.ROOT);
        while (candidate.startsWith(".")) {
            candidate = candidate.substring(1);
        }
        if (candidate.isEmpty()) {
            return false;
        }
        return target.equals(candidate) || target.endsWith("." + candidate);
    }

    /**
     * Diagnostic entry point for device-side verification failures. It installs the APK,
     * then links and initializes every class in the converted extension jar, reporting
     * the first ten failures with their full cause chains.
     */
    public static synchronized String diagnose(String apkPath, String workDirectory) {
        long started = System.currentTimeMillis();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", false);
        try {
            if (apkPath == null || workDirectory == null) {
                throw new IllegalArgumentException("apkPath and workDirectory are required");
            }
            Path apk = Paths.get(apkPath);
            Path work = Paths.get(workDirectory);
            Files.createDirectories(work);
            String installReport = install(apkPath, workDirectory, PROBE_SIGNER);
            out.put("installOk", Boolean.TRUE.equals(jsonBoolean(installReport, "ok")));
            out.put("install", installReport);
            if (!Boolean.TRUE.equals(jsonBoolean(installReport, "ok"))) {
                throw new SecurityException("Diagnostic install failed. No extension class was initialized.");
            }

            EngineSupport.Inspect inspect = EngineSupport.inspect(apk, PROBE_SIGNER);
            requireTrusted(work, inspect.packageName, inspect.signerSha256);
            Path jar = storedPath(work,
                    string((JsonObject) JSON.parseToJsonElement(installReport), "jar"));
            out.put("jar", jar.toString());
            if (!Files.isRegularFile(jar)) {
                out.put("error", "converted jar not found after install");
                out.put("durationMs", System.currentTimeMillis() - started);
                return toJson(out);
            }

            ClassLoader parent = EngineSupport.engineClassLoader();
            out.put("loaderParent", EngineSupport.describeLoader(parent));
            List<String> names = EngineSupport.classNames(jar);
            out.put("classes", names.size());
            List<Object> failures = new ArrayList<>();
            int checked = 0;
            try (java.net.URLClassLoader loader = EngineSupport.newLoader(jar)) {
                out.put("loader", EngineSupport.describeLoader(loader));
                for (String name : names) {
                    checked++;
                    String phase = "link";
                    try {
                        Class.forName(name, false, loader);
                        phase = "initialize";
                        Class.forName(name, true, loader);
                    } catch (Throwable error) {
                        Map<String, Object> failure = new LinkedHashMap<>();
                        failure.put("class", name);
                        failure.put("phase", phase);
                        failure.put("error", describe(error));
                        failures.add(failure);
                        if (failures.size() >= 10) break;
                    }
                }
            }
            out.put("checked", checked);
            out.put("failures", failures);
            out.put("ok", failures.isEmpty());
            out.put("durationMs", System.currentTimeMillis() - started);
            return toJson(out);
        } catch (Throwable error) {
            out.put("error", describe(error));
            out.put("durationMs", System.currentTimeMillis() - started);
            return toJson(out);
        }
    }

    public static synchronized String probeReport() {
        Path work = Paths.get(System.getProperty("youshiki.probe.work",
                Paths.get(System.getProperty("user.home", "."), "YoushikiProbe").toString()));
        List<String> searched = new ArrayList<>();
        Path apk = null;
        String explicit = System.getProperty("youshiki.probe.apk");
        if (explicit != null && !explicit.isBlank()) {
            apk = Paths.get(explicit);
            searched.add(explicit);
        }
        if (apk == null || !Files.isRegularFile(apk)) {
            List<Path> candidates = List.of(
                    work.resolve("Fixtures").resolve(PROBE_APK),
                    work.resolve(PROBE_APK),
                    Paths.get(System.getProperty("user.home", "."), "Documents", PROBE_APK),
                    Paths.get(System.getProperty("java.io.tmpdir", "."), PROBE_APK));
            for (Path candidate : candidates) {
                searched.add(candidate.toString());
                if (Files.isRegularFile(candidate)) {
                    apk = candidate;
                    break;
                }
            }
        }
        if (apk == null || !Files.isRegularFile(apk)) {
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("ok", false);
            out.put("error", "fixture not found: " + PROBE_APK);
            out.put("searched", searched);
            out.put("hint", "set -Dyoushiki.probe.apk=<path> or copy the fixture into <work>/Fixtures");
            return toJson(out);
        }
        long start = System.currentTimeMillis();
        long[] last = {start};
        List<Object> steps = new ArrayList<>();
        try {
            String wrongSigner = "0".repeat(64);
            String rejected = install(apk.toString(), work.toString(), wrongSigner);
            boolean trustOk = !Boolean.TRUE.equals(jsonBoolean(rejected, "ok"))
                    && jsonString(rejected, "error").contains("signer");
            Map<String, Object> trustStep = new LinkedHashMap<>();
            trustStep.put("name", "reject-wrong-signer");
            trustStep.put("ok", trustOk);
            trustStep.put("report", rejected);
            trustStep.put("ms", System.currentTimeMillis() - last[0]);
            steps.add(trustStep);
            last[0] = System.currentTimeMillis();
            String install = install(apk.toString(), work.toString(), PROBE_SIGNER);
            steps.add(stepTimed("install", install, last));
            String sources = listSources(work.toString());
            steps.add(stepTimed("listSources", sources, last));
            String sourceId = firstSourceId(sources);
            if (sourceId == null) {
                throw new IllegalStateException("listSources returned no source");
            }
            String search = search(sourceId, "tower of god", "1", "{}");
            steps.add(stepTimed("search", search, last));
            String mangaUrl = firstMangaUrl(search);
            if (mangaUrl == null) throw new IllegalStateException("search returned no manga");
            String details = details(sourceId, mangaUrl);
            steps.add(stepTimed("details", details, last));
            String chapters = chapters(sourceId, mangaUrl);
            steps.add(stepTimed("chapters", chapters, last));
            String chapterUrl = firstChapterUrl(chapters);
            if (chapterUrl == null) throw new IllegalStateException("chapters returned no chapter");
            String pages = pages(sourceId, chapterUrl);
            steps.add(stepTimed("pages", pages, last));
            String pageUrl = firstPageUrl(pages);
            if (pageUrl == null) throw new IllegalStateException("pages returned no page");
            String image = image(sourceId, pageUrl);
            steps.add(stepTimed("image", image, last));
            String imageSha = jsonString(image, "sha256");
            boolean ok = steps.stream().allMatch(item -> Boolean.TRUE.equals(((Map<?, ?>) item).get("ok")))
                    && PROBE_IMAGE_SHA.equals(imageSha);
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("ok", ok);
            out.put("fixture", apk.toString());
            out.put("imageSha256", imageSha);
            out.put("expectedImageSha256", PROBE_IMAGE_SHA);
            out.put("imageHashMatches", PROBE_IMAGE_SHA.equals(imageSha));
            out.put("durationMs", System.currentTimeMillis() - start);
            out.put("trustRejectsWrongSigner", trustOk);
            out.put("steps", steps);
            return toJson(out);
        } catch (Throwable error) {
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("ok", false);
            out.put("error", describe(error));
            out.put("fixture", apk.toString());
            out.put("durationMs", System.currentTimeMillis() - start);
            out.put("steps", steps);
            return toJson(out);
        }
    }

    private static Map<String, Object> stepTimed(String name, String report, long[] last) {
        Map<String, Object> item = step(name, report);
        long now = System.currentTimeMillis();
        item.put("ms", now - last[0]);
        last[0] = now;
        return item;
    }

    private static Map<String, Object> step(String name, String report) {
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("name", name);
        item.put("ok", Boolean.TRUE.equals(jsonBoolean(report, "ok")));
        item.put("report", report);
        return item;
    }

    private static Path requireWork(String workDirectory) throws Exception {
        if (workDirectory == null || workDirectory.isBlank()) {
            throw new IllegalArgumentException("workDirectory is required");
        }
        Path work = Paths.get(workDirectory);
        Files.createDirectories(work.resolve("Extensions"));
        Files.createDirectories(work.resolve("Pages"));
        Files.createDirectories(work.resolve("Covers"));
        Files.createDirectories(work.resolve("Downloads"));
        ensureRuntime(work);
        return work;
    }

    private static void ensureRuntime(Path work) {
        if (runtime != null && work.equals(currentWork)) {
            return;
        }
        Lock write = LIFECYCLE.writeLock();
        write.lock();
        try {
            if (runtime != null && work.equals(currentWork)) {
                return;
            }
            synchronized (LOADED) {
                for (EngineSupport.Loaded loaded : LOADED.values()) {
                    try {
                        loaded.close();
                    } catch (IOException ignored) {
                    }
                }
                LOADED.clear();
                runtime = EngineSupport.prepareRuntime(work.resolve("Runtime").toFile());
                currentWork = work;
            }
        } finally {
            write.unlock();
        }
    }

    private static String cacheKey(String packageName, long versionCode) {
        return packageName + "#" + versionCode;
    }

    /// Forgets the loaded sources of one installed extension. The preference screen is rebuilt by
    /// the next request, which reads the current store.
    private static void releaseExtension(Installed installed) {
        if (installed == null) {
            return;
        }
        synchronized (LOADED) {
            EngineSupport.Loaded loaded = LOADED.remove(cacheKey(installed.packageName, installed.versionCode));
            if (loaded != null) {
                try {
                    loaded.close();
                } catch (IOException ignored) {
                    // A closing loader is not a reason to fail a saved preference.
                }
            }
        }
    }

    /// The app data container path changes on reinstall, so the index keeps paths
    /// relative to the work directory. An absolute path is still accepted.
    private static Path storedPath(Path work, String stored) {
        Path path = Paths.get(stored);
        return path.isAbsolute() ? path : work.resolve(path);
    }

    /// New records name an immutable candidate. Old absolute records use the canonical
    /// package/version path after the app container moves.
    private static Path extensionJar(Path work, Installed entry) {
        Path canonical = work.resolve("Extensions")
                .resolve(entry.packageName)
                .resolve(Long.toString(entry.versionCode))
                .resolve("extension.jar");
        Path recorded = storedPath(work, entry.jarPath);
        return !Files.exists(recorded) && Paths.get(entry.jarPath).isAbsolute() ? canonical : recorded;
    }

    static void requireTrusted(Path work, String packageName, String signer) throws Exception {
        Path file = work.resolve("extension-trust.json");
        if (!Files.isRegularFile(file) || Files.size(file) > 1024 * 1024) {
            throw new SecurityException("Extension trust is missing or unreadable. Trust the signer first.");
        }
        JsonElement document = JSON.parseToJsonElement(Files.readString(file, StandardCharsets.UTF_8));
        if (!(document instanceof JsonObject envelope)
                || !(envelope.get("schemaVersion") instanceof JsonPrimitive version)
                || version.isString() || !"1".equals(version.getContent())
                || !(envelope.get("payload") instanceof JsonArray entries)) {
            throw new SecurityException("Extension trust has an unsupported format.");
        }
        boolean trusted = false;
        for (JsonElement element : entries) {
            if (!(element instanceof JsonObject entry)) {
                throw new SecurityException("Extension trust contains an invalid entry.");
            }
            String approvedPackage = string(entry, "packageName");
            String approvedSigner = string(entry, "signer");
            if (approvedPackage.isBlank() || !approvedSigner.matches("[0-9a-fA-F]{64}")) {
                throw new SecurityException("Extension trust contains an invalid package or signer.");
            }
            trusted |= approvedPackage.equals(packageName) && approvedSigner.equalsIgnoreCase(signer);
        }
        if (!trusted) {
            throw new SecurityException("Extension signer is not trusted: " + packageName);
        }
    }

    static void requireContentAllowed(Path work, String warning) throws Exception {
        Path file = work.resolve("source-policy.json");
        if (!Files.exists(file)) return;
        if (!Files.isRegularFile(file) || Files.size(file) > 1024 * 1024) {
            throw new SecurityException("The source content policy cannot be read.");
        }
        JsonElement document = JSON.parseToJsonElement(Files.readString(file, StandardCharsets.UTF_8));
        if (!(document instanceof JsonObject envelope)
                || !(envelope.get("schemaVersion") instanceof JsonPrimitive version)
                || version.isString() || !"1".equals(version.getContent())
                || !(envelope.get("payload") instanceof JsonObject policy)
                || !(policy.get("applyToInstalled") instanceof JsonPrimitive apply)
                || apply.isString() || !Set.of("true", "false").contains(apply.getContent())
                || !(policy.get("allowed") instanceof JsonArray values)) {
            throw new SecurityException("The source content policy has an unsupported format.");
        }
        Set<String> allowed = new LinkedHashSet<>();
        for (JsonElement value : values) {
            if (!(value instanceof JsonPrimitive name) || !name.isString()
                    || !Set.of("SAFE", "MIXED", "NSFW").contains(name.getContent())) {
                throw new SecurityException("The source content policy contains an invalid warning.");
            }
            allowed.add(name.getContent());
        }
        if ("false".equals(apply.getContent()) || allowed.containsAll(Set.of("SAFE", "MIXED", "NSFW"))) return;
        if (!allowed.contains(warning)) {
            throw new SecurityException("The extension content warning is not allowed: " + warning);
        }
    }

    private static EngineSupport.Loaded load(Path work, Installed entry) throws Exception {
        requireTrusted(work, entry.packageName, entry.signer);
        requireContentAllowed(work, entry.contentWarning);
        String key = cacheKey(entry.packageName, entry.versionCode);
        synchronized (LOADED) {
            EngineSupport.Loaded loaded = LOADED.get(key);
            if (loaded != null) {
                return loaded;
            }
            Path jar = extensionJar(work, entry);
            if (!Files.exists(jar)) {
                throw new IllegalStateException("extension jar is missing: " + jar);
            }
            loaded = EngineSupport.load(jar, entry.factory, entry.packageName);
            LOADED.put(key, loaded);
            return loaded;
        }
    }

    // ---- Filters -------------------------------------------------------------------------
    // A node is {index,type,name,state,values,children}. The list from the source is the
    // only truth: a request must match it by count, order, type, name and values.

    static List<Object> filterNodes(FilterList filters) {
        if (filters == null) {
            return new ArrayList<>();
        }
        return filterNodes(filters, "");
    }

    static String filterTreeJson(FilterList filters) {
        return toJson(filterNodes(filters));
    }

    private static List<Object> filterNodes(List<? extends Filter<?>> filters, String path) {
        List<Object> nodes = new ArrayList<>();
        for (int i = 0; i < filters.size(); i++) {
            String nodePath = path.isEmpty() ? Integer.toString(i) : path + "/" + i;
            nodes.add(filterNode(filters.get(i), i, nodePath));
        }
        return nodes;
    }

    private static Map<String, Object> filterNode(Filter<?> filter, int index, String path) {
        String type = filterType(filter, path);
        Map<String, Object> node = new LinkedHashMap<>();
        node.put("index", index);
        node.put("type", type);
        node.put("name", filter.getName() == null ? "" : filter.getName());
        List<Object> values = new ArrayList<>();
        List<Object> children = new ArrayList<>();
        Object state = filter.getState();
        switch (type) {
            case "header", "separator", "group" -> node.put("state", null);
            case "text" -> node.put("state", state == null ? "" : state);
            case "check", "triState" -> node.put("state", state);
            case "select" -> {
                node.put("state", state);
                values.addAll(((Filter.Select<?>) filter).getDisplayValues());
            }
            case "sort" -> {
                Filter.Sort sort = (Filter.Sort) filter;
                if (state instanceof Filter.Sort.Selection selection) {
                    Map<String, Object> sortState = new LinkedHashMap<>();
                    sortState.put("index", selection.getIndex());
                    sortState.put("ascending", selection.getAscending());
                    node.put("state", sortState);
                } else {
                    node.put("state", null);
                }
                for (String value : sort.getValues()) {
                    values.add(value);
                }
            }
            default -> node.put("state", null);
        }
        if (type.equals("group")) {
            children = filterNodes(groupChildren(filter, path), path);
        }
        node.put("values", values);
        node.put("children", children);
        return node;
    }

    private static String filterType(Filter<?> filter, String path) {
        if (filter instanceof Filter.Header) return "header";
        if (filter instanceof Filter.Separator) return "separator";
        if (filter instanceof Filter.Text) return "text";
        if (filter instanceof Filter.CheckBox) return "check";
        if (filter instanceof Filter.TriState) return "triState";
        if (filter instanceof Filter.Select) return "select";
        if (filter instanceof Filter.Sort) return "sort";
        if (filter instanceof Filter.Group) return "group";
        throw new IllegalArgumentException("unsupported filter type "
                + filter.getClass().getName() + " at " + path);
    }

    private static List<Filter<?>> groupChildren(Filter<?> filter, String path) {
        if (!(filter.getState() instanceof List<?> state)) {
            throw new IllegalArgumentException("group filter has no children at " + path);
        }
        List<Filter<?>> children = new ArrayList<>();
        for (Object element : state) {
            if (!(element instanceof Filter<?> child)) {
                throw new IllegalArgumentException(
                        "group filter child is not a Filter at " + path);
            }
            children.add(child);
        }
        return children;
    }

    static boolean applyFilterJson(FilterList filters, String json) {
        JsonElement root;
        try {
            root = JSON.parseToJsonElement(json);
        } catch (Throwable error) {
            throw new IllegalArgumentException("filters is not valid JSON: "
                    + error.getMessage(), error);
        }
        if (root instanceof JsonObject object && object.isEmpty()) {
            // Older callers send {} to mean "no filter input". Keep that working.
            return false;
        }
        JsonArray nodes;
        if (root instanceof JsonArray array) {
            nodes = array;
        } else if (root instanceof JsonObject object
                && object.get("filters") instanceof JsonArray array) {
            nodes = array;
        } else {
            throw new IllegalArgumentException(
                    "filters must be the array returned by filters(sourceId)");
        }
        applyFilterNodes(filters == null ? new FilterList() : filters, nodes, "");
        return true;
    }

    private static void applyFilterNodes(List<? extends Filter<?>> filters, JsonArray nodes,
                                         String path) {
        if (filters.size() != nodes.size()) {
            throw new IllegalArgumentException("filter count mismatch at " + describePath(path)
                    + ": source has " + filters.size() + ", request has " + nodes.size());
        }
        for (int i = 0; i < filters.size(); i++) {
            Filter<?> filter = filters.get(i);
            String nodePath = path.isEmpty() ? Integer.toString(i) : path + "/" + i;
            if (!(nodes.get(i) instanceof JsonObject node)) {
                throw new IllegalArgumentException("filter node " + nodePath + " must be an object");
            }
            String expectedType = filterType(filter, nodePath);
            int index = intField(node, "index", nodePath);
            if (index != i) {
                throw new IllegalArgumentException("filter node " + nodePath
                        + " is at index " + i + ", request says " + index);
            }
            String type = stringField(node, "type", nodePath);
            if (!expectedType.equals(type)) {
                throw new IllegalArgumentException("filter node " + nodePath + " is "
                        + expectedType + ", request says " + type);
            }
            String name = filter.getName() == null ? "" : filter.getName();
            String requestedName = stringField(node, "name", nodePath);
            if (!name.equals(requestedName)) {
                throw new IllegalArgumentException("filter node " + nodePath + " is named "
                        + name + ", request says " + requestedName);
            }
            validateFilterValues(filter, node, nodePath);
            applyFilterState(filter, node, nodePath);
        }
    }

    private static void validateFilterValues(Filter<?> filter, JsonObject node, String path) {
        JsonElement values = node.get("values");
        if (values == null || values instanceof JsonNull) {
            return;
        }
        if (!(values instanceof JsonArray array)) {
            throw new IllegalArgumentException("filter node " + path + " values must be an array");
        }
        List<String> expected = filterValues(filter, path);
        if (array.size() != expected.size()) {
            throw new IllegalArgumentException("filter node " + path + " has "
                    + expected.size() + " values, request has " + array.size());
        }
        for (int i = 0; i < expected.size(); i++) {
            JsonElement element = array.get(i);
            String provided = element instanceof JsonPrimitive primitive
                    ? primitive.getContent() : null;
            if (!expected.get(i).equals(provided)) {
                throw new IllegalArgumentException("filter node " + path + " value " + i
                        + " is " + expected.get(i) + ", request says " + provided);
            }
        }
    }

    private static List<String> filterValues(Filter<?> filter, String path) {
        List<String> values = new ArrayList<>();
        String type = filterType(filter, path);
        if (type.equals("select")) {
            values.addAll(((Filter.Select<?>) filter).getDisplayValues());
        } else if (type.equals("sort")) {
            for (String value : ((Filter.Sort) filter).getValues()) {
                values.add(value);
            }
        }
        return values;
    }

    private static void applyFilterState(Filter<?> filter, JsonObject node, String path) {
        String type = filterType(filter, path);
        JsonElement state = node.get("state");
        switch (type) {
            case "header", "separator" -> {
                if (state != null && !(state instanceof JsonNull)) {
                    throw new IllegalArgumentException(
                            "filter node " + path + " takes no state");
                }
                rejectFilterChildren(node, path);
            }
            case "text" -> setFilterState(filter, jsonString(state,
                    "text filter " + path + " needs a string state"));
            case "check" -> setFilterState(filter, jsonBoolean(state,
                    "check filter " + path + " needs a boolean state"));
            case "triState" -> {
                int value = intState(state, path);
                if (value < 0 || value > 2) {
                    throw new IllegalArgumentException(
                            "triState filter " + path + " needs 0, 1 or 2");
                }
                setFilterState(filter, value);
            }
            case "select" -> {
                int value = intState(state, path);
                int count = ((Filter.Select<?>) filter).getValues().length;
                if (value < 0 || value >= count) {
                    throw new IllegalArgumentException("select filter " + path + " index "
                            + value + " is outside 0.." + (count - 1));
                }
                setFilterState(filter, value);
            }
            case "sort" -> {
                if (!(state instanceof JsonObject sortState)) {
                    throw new IllegalArgumentException("sort filter " + path
                            + " needs {\"index\":n,\"ascending\":bool}");
                }
                int index = intField(sortState, "index", path);
                boolean ascending = jsonBoolean(sortState.get("ascending"),
                        "sort filter " + path + " needs a boolean ascending");
                int count = ((Filter.Sort) filter).getValues().length;
                if (index < 0 || index >= count) {
                    throw new IllegalArgumentException("sort filter " + path + " index "
                            + index + " is outside 0.." + (count - 1));
                }
                setFilterState(filter, new Filter.Sort.Selection(index, ascending));
            }
            case "group" -> {
                JsonElement children = node.get("children");
                if (!(children instanceof JsonArray array)) {
                    throw new IllegalArgumentException("group filter " + path
                            + " needs a children array");
                }
                applyFilterNodes(groupChildren(filter, path), array, path);
            }
            default -> throw new IllegalArgumentException(
                    "filter node " + path + " has no state");
        }
    }

    private static void rejectFilterChildren(JsonObject node, String path) {
        JsonElement children = node.get("children");
        if (children == null || children instanceof JsonNull) {
            return;
        }
        if (children instanceof JsonArray array && array.isEmpty()) {
            return;
        }
        throw new IllegalArgumentException("filter node " + path + " takes no children");
    }

    @SuppressWarnings({"rawtypes", "unchecked"})
    private static void setFilterState(Filter filter, Object state) {
        filter.setState(state);
    }

    private static int intField(JsonObject object, String key, String path) {
        return jsonInt(object.get(key), "filter node " + path + " needs an integer " + key);
    }

    private static int intState(JsonElement state, String path) {
        return jsonInt(state, "filter node " + path + " needs an integer state");
    }

    private static String stringField(JsonObject object, String key, String path) {
        return jsonString(object.get(key), "filter node " + path + " needs a string " + key);
    }

    private static JsonPrimitive jsonPrimitive(JsonElement element, String message) {
        if (!(element instanceof JsonPrimitive)) {
            throw new IllegalArgumentException(message);
        }
        return (JsonPrimitive) element;
    }

    private static String jsonString(JsonElement element, String message) {
        JsonPrimitive primitive = jsonPrimitive(element, message);
        if (!primitive.isString()) {
            throw new IllegalArgumentException(message);
        }
        return primitive.getContent();
    }

    private static int jsonInt(JsonElement element, String message) {
        JsonPrimitive primitive = jsonPrimitive(element, message);
        if (primitive.isString()) {
            throw new IllegalArgumentException(message);
        }
        try {
            return Integer.parseInt(primitive.getContent());
        } catch (NumberFormatException error) {
            throw new IllegalArgumentException(message, error);
        }
    }

    private static boolean jsonBoolean(JsonElement element, String message) {
        JsonPrimitive primitive = jsonPrimitive(element, message);
        String raw = primitive.getContent();
        if (primitive.isString() || (!raw.equals("true") && !raw.equals("false"))) {
            throw new IllegalArgumentException(message);
        }
        return Boolean.parseBoolean(raw);
    }

    private static String describePath(String path) {
        return path.isEmpty() ? "root" : path;
    }

    // ---- Source preferences -------------------------------------------------------------

    private static PreferenceScreen preferenceScreen(Source source) {
        if (!(source instanceof ConfigurableSource configurable)) {
            throw new IllegalArgumentException("source has no preferences: " + source.getName());
        }
        if (runtime == null) {
            throw new IllegalStateException("engine runtime is not ready; call listSources first");
        }
        PreferenceScreen screen = new PreferenceScreen(runtime.application);
        try {
            configurable.setupPreferenceScreen(screen);
        } catch (Throwable error) {
            throw new IllegalStateException(
                    "source preferences cannot run in this engine: " + describe(error), error);
        }
        return screen;
    }

    private static SharedPreferences sourcePreferences(Source source) {
        if (!(source instanceof ConfigurableSource configurable)) {
            throw new IllegalArgumentException("source has no preferences: " + source.getName());
        }
        SharedPreferences store = configurable.getSourcePreferences();
        if (store == null) {
            throw new IllegalStateException("source returned no preference store");
        }
        return store;
    }

    private static List<Object> preferenceItems(Source source, PreferenceScreen screen) {
        SharedPreferences store = sourcePreferences(source);
        List<Preference> flat = new ArrayList<>();
        flattenPreferences(screen.getPreferences(), flat);
        List<Object> items = new ArrayList<>();
        for (Preference preference : flat) {
            items.add(preferenceJson(preference, store));
        }
        return items;
    }

    private static void flattenPreferences(List<? extends Preference> preferences,
                                           List<Preference> out) {
        for (Preference preference : preferences) {
            if (preference instanceof PreferenceScreen nested) {
                flattenPreferences(nested.getPreferences(), out);
            } else {
                out.add(preference);
            }
        }
    }

    private static Map<String, Preference> preferenceIndex(PreferenceScreen screen) {
        List<Preference> flat = new ArrayList<>();
        flattenPreferences(screen.getPreferences(), flat);
        Map<String, Preference> index = new LinkedHashMap<>();
        for (Preference preference : flat) {
            String key = preference.getKey();
            if (key == null || key.isBlank()) {
                continue;
            }
            if (index.put(key, preference) != null) {
                throw new IllegalStateException("duplicate preference key: " + key);
            }
        }
        return index;
    }

    private static Map<String, Object> preferenceJson(Preference preference,
                                                      SharedPreferences store) {
        String key = preference.getKey() == null ? "" : preference.getKey();
        String type = preferenceType(preference, key);
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("key", key);
        item.put("type", type);
        item.put("title", text(preference.getTitle()));
        item.put("summary", text(preference.getSummary()));
        item.put("visible", preference.isVisible());
        item.put("enabled", preference.isEnabled());
        item.put("value", preferenceCurrentValue(preference, type, key, store));
        item.put("defaultValue", preferenceDefaultValue(preference, type));
        List<Object> entries = new ArrayList<>();
        List<Object> entryValues = new ArrayList<>();
        if (preference instanceof ListPreference list) {
            for (CharSequence entry : list.getEntries()) entries.add(text(entry));
            for (CharSequence entry : list.getEntryValues()) entryValues.add(text(entry));
        } else if (preference instanceof MultiSelectListPreference multi) {
            for (CharSequence entry : multi.getEntries()) entries.add(text(entry));
            for (CharSequence entry : multi.getEntryValues()) entryValues.add(text(entry));
        }
        item.put("entries", entries);
        item.put("entryValues", entryValues);
        if (preference instanceof EditTextPreference edit) {
            item.put("input", editTextInput(edit));
        }
        return item;
    }

    /**
     * Binds the source's real listener against the preference-input model and reports the
     * exact constraints it sets. No Android view, dialog, or text event exists here.
     */
    private static Map<String, Object> editTextInput(EditTextPreference preference) {
        Map<String, Object> input = new LinkedHashMap<>();
        EditTextPreference.OnBindEditTextListener listener =
                preference.getOnBindEditTextListener();
        if (listener == null) {
            return input;
        }
        EditText field = new EditText(runtime.application);
        boolean bound = true;
        try {
            listener.onBindEditText(field);
        } catch (Throwable error) {
            bound = false;
            input.put("error", describe(error));
        }
        input.put("bound", bound);
        input.put("inputType", field.getInputType());
        input.put("hint", text(field.getHint()));
        input.put("singleLine", field.isSingleLine());
        input.put("text", text(field.getText()));
        if (field.getError() != null) {
            input.put("errorText", text(field.getError()));
        }
        return input;
    }

    private static String preferenceType(Preference preference, String key) {
        if (preference instanceof EditTextPreference) return "editText";
        if (preference instanceof ListPreference) return "list";
        if (preference instanceof MultiSelectListPreference) return "multiSelect";
        if (preference instanceof CheckBoxPreference) return "checkBox";
        if (preference instanceof SwitchPreferenceCompat) return "switch";
        if (preference.getClass() == Preference.class) return "preference";
        throw new IllegalArgumentException("unsupported preference type "
                + preference.getClass().getName() + (key.isEmpty() ? "" : " for key " + key));
    }

    private static Object preferenceCurrentValue(Preference preference, String type, String key,
                                                 SharedPreferences store) {
        if (key.isEmpty()) {
            return null;
        }
        switch (type) {
            case "editText", "list" -> {
                String fallback = preferenceDefaultString(preference);
                if (!store.contains(key)) {
                    return fallback == null ? "" : fallback;
                }
                return store.getString(key, fallback == null ? "" : fallback);
            }
            case "switch", "checkBox" -> {
                boolean fallback = preferenceDefaultBoolean(preference);
                return store.contains(key) ? store.getBoolean(key, fallback) : fallback;
            }
            case "multiSelect" -> {
                Set<String> fallback = preferenceDefaultSet(preference);
                Set<String> stored = store.contains(key)
                        ? store.getStringSet(key, fallback) : fallback;
                List<Object> values = new ArrayList<>();
                if (stored != null) values.addAll(stored);
                return values;
            }
            default -> {
                return null;
            }
        }
    }

    private static Object preferenceDefaultValue(Preference preference, String type) {
        switch (type) {
            case "editText", "list" -> {
                return preferenceDefaultString(preference);
            }
            case "switch", "checkBox" -> {
                return preferenceDefaultBoolean(preference);
            }
            case "multiSelect" -> {
                List<Object> values = new ArrayList<>(preferenceDefaultSet(preference));
                return values;
            }
            default -> {
                return null;
            }
        }
    }

    private static String preferenceDefaultString(Preference preference) {
        Object value = preference.getDefaultValue();
        if (value == null) {
            return null;
        }
        if (value instanceof CharSequence || value instanceof Number || value instanceof Boolean) {
            return String.valueOf(value);
        }
        return null;
    }

    private static boolean preferenceDefaultBoolean(Preference preference) {
        Object value = preference.getDefaultValue();
        return value instanceof Boolean flag && flag;
    }

    private static Set<String> preferenceDefaultSet(Preference preference) {
        Set<String> values = new LinkedHashSet<>();
        if (preference.getDefaultValue() instanceof Set<?> raw) {
            for (Object element : raw) {
                if (element instanceof String text) values.add(text);
            }
        }
        return values;
    }

    private static Object preferenceValue(Preference preference, String type, JsonElement state,
                                          String key) {
        if (state == null || state instanceof JsonNull) {
            throw new IllegalArgumentException("preference " + key + " needs a " + type + " value");
        }
        switch (type) {
            case "editText", "list" -> {
                String value = jsonString(state, "preference " + key + " needs a string value");
                if (type.equals("list")) {
                    List<String> allowed = new ArrayList<>();
                    for (CharSequence entry : ((ListPreference) preference).getEntryValues()) {
                        allowed.add(text(entry));
                    }
                    if (!allowed.isEmpty() && !allowed.contains(value)) {
                        throw new IllegalArgumentException("preference " + key + " value "
                                + value + " is not one of " + allowed);
                    }
                }
                return value;
            }
            case "switch", "checkBox" -> {
                return jsonBoolean(state, "preference " + key + " needs a boolean value");
            }
            case "multiSelect" -> {
                if (!(state instanceof JsonArray array)) {
                    throw new IllegalArgumentException("preference " + key
                            + " needs an array of strings");
                }
                List<String> allowed = new ArrayList<>();
                for (CharSequence entry : ((MultiSelectListPreference) preference).getEntryValues()) {
                    allowed.add(text(entry));
                }
                Set<String> values = new LinkedHashSet<>();
                for (JsonElement element : array) {
                    String value = jsonString(element,
                            "preference " + key + " needs an array of strings");
                    if (!allowed.isEmpty() && !allowed.contains(value)) {
                        throw new IllegalArgumentException("preference " + key + " value "
                                + value + " is not one of " + allowed);
                    }
                    values.add(value);
                }
                return values;
            }
            default -> throw new IllegalArgumentException(
                    "preference " + key + " has no settable value");
        }
    }

    @SuppressWarnings("unchecked")
    private static void persistPreference(SharedPreferences store, String type, String key,
                                          Object value) {
        SharedPreferences.Editor editor = store.edit();
        switch (type) {
            case "editText", "list" -> editor.putString(key, (String) value);
            case "switch", "checkBox" -> editor.putBoolean(key, (Boolean) value);
            case "multiSelect" -> editor.putStringSet(key, new LinkedHashSet<>((Set<String>) value));
            default -> throw new IllegalArgumentException("preference " + key + " cannot be saved");
        }
        if (!editor.commit()) {
            throw new IllegalStateException("could not save preference " + key);
        }
    }

    @SuppressWarnings("unchecked")
    private static void applyPreference(Preference preference, String type, Object value) {
        switch (type) {
            case "editText" -> ((EditTextPreference) preference).setText((String) value);
            case "list" -> ((ListPreference) preference).setValue((String) value);
            case "switch", "checkBox" -> ((TwoStatePreference) preference)
                    .setChecked((Boolean) value);
            case "multiSelect" -> ((MultiSelectListPreference) preference)
                    .setValues(new LinkedHashSet<>((Set<String>) value));
            default -> {
            }
        }
    }

    private static void move(Path from, Path to) throws IOException {
        try {
            Files.move(from, to, StandardCopyOption.REPLACE_EXISTING,
                    StandardCopyOption.ATOMIC_MOVE);
        } catch (Exception error) {
            Files.move(from, to, StandardCopyOption.REPLACE_EXISTING);
        }
    }

    private static final class Resolved {
        final Installed installed;
        final Source source;

        Resolved(Installed installed, Source source) {
            this.installed = installed;
            this.source = source;
        }
    }

    private static Resolved resolve(String sourceId) throws Exception {
        Path work = currentWork;
        if (work == null || runtime == null) {
            throw new IllegalStateException(
                    "engine is not prepared; call prepare(workDirectory) first");
        }
        if (sourceId == null) throw new IllegalArgumentException("sourceId is required");
        int split = sourceId.lastIndexOf('#');
        if (split <= 0 || split == sourceId.length() - 1) {
            throw new IllegalArgumentException("sourceId must be <package>#<index>");
        }
        String packageName = sourceId.substring(0, split);
        if (packageName.equals("stub")) {
            throw new IllegalArgumentException("source not installed: " + sourceId);
        }
        int index;
        try {
            index = Integer.parseInt(sourceId.substring(split + 1));
        } catch (NumberFormatException e) {
            throw new IllegalArgumentException("source id is not usable: " + sourceId);
        }
        Installed installed = null;
        for (Installed entry : readIndex(work)) {
            if (entry.packageName.equals(packageName)) {
                installed = entry;
                break;
            }
        }
        if (installed == null) {
            throw new IllegalArgumentException("extension not installed: " + packageName);
        }
        EngineSupport.Loaded loaded = load(work, installed);
        if (index < 0 || index >= loaded.sources.size()) {
            throw new IllegalArgumentException("source index out of range: " + index);
        }
        return new Resolved(installed, loaded.sources.get(index));
    }

    private static List<SourceInfo> sourceInfo(List<Source> sources) {
        List<SourceInfo> list = new ArrayList<>();
        for (Source source : sources) {
            list.add(sourceInfo(source));
        }
        return list;
    }

    private static SourceInfo sourceInfo(Source source) {
        SourceInfo info = new SourceInfo();
        info.name = source.getName() == null ? "" : source.getName();
        info.lang = source.getLang() == null ? "" : source.getLang();
        info.baseUrl = source instanceof HttpSource ? ((HttpSource) source).getBaseUrl() : "";
        info.supportsLatest = source.getSupportsLatest();
        info.stableId = stableId(source);
        return info;
    }

    /**
     * The 1.6 Source interface makes getId abstract. A rare 1.4 source that never
     * implemented it must not break install or listing, so an unavailable id is "".
     */
    private static String stableId(Source source) {
        try {
            return Long.toString(source.getId());
        } catch (Throwable error) {
            return "";
        }
    }

    private static Map<String, Object> sourceJson(String packageName, int index, SourceInfo info, String contentWarning) {
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("sourceId", packageName + "#" + index);
        item.put("stableId", info.stableId);
        item.put("package", packageName);
        item.put("index", index);
        item.put("name", info.name);
        item.put("lang", info.lang);
        item.put("baseUrl", info.baseUrl);
        item.put("supportsLatest", info.supportsLatest);
        item.put("contentWarning", contentWarning);
        return item;
    }

    /**
     * Reads a Kotlin field that may still be a `lateinit`. A source that leaves a field unset must
     * not fail the whole response: Mihon shows the field it has, and the app keeps the entry value.
     */
    private static String text(java.util.function.Supplier<String> reader) {
        try {
            String value = reader.get();
            return value == null ? "" : value;
        } catch (RuntimeException notInitialized) {
            return "";
        }
    }

    private static Map<String, Object> mangaJson(Source source, SManga manga) {
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("title", text(manga::getTitle));
        item.put("url", relative(source, text(manga::getUrl)));
        item.put("thumbnailUrl", text(manga::getThumbnail_url));
        item.put("artist", text(manga::getArtist));
        item.put("author", text(manga::getAuthor));
        item.put("status", manga.getStatus());
        item.put("description", text(manga::getDescription));
        item.put("genre", text(manga::getGenre));
        return item;
    }

    private static List<Object> mangasJson(Source source, MangasPage page) {
        List<Object> mangas = new ArrayList<>();
        if (page == null || page.getMangas() == null) {
            return mangas;
        }
        for (SManga manga : page.getMangas()) {
            mangas.add(mangaJson(source, manga));
        }
        return mangas;
    }

    private static int pageNumber(String page) {
        int value;
        try {
            value = Integer.parseInt(page == null || page.isBlank() ? "1" : page);
        } catch (NumberFormatException error) {
            value = 1;
        }
        return Math.max(value, 1);
    }

    private static String text(CharSequence value) {
        return value == null ? "" : value.toString();
    }

    /// A JSON number as a float, with a fallback for a missing or non-numeric field.
    private static Float number(JsonObject object, String key, float fallback) {
        JsonElement value = object.get(key);
        if (value == null || value instanceof JsonNull) {
            return fallback;
        }
        try {
            return Float.parseFloat(((JsonPrimitive) value).getContent());
        } catch (Throwable error) {
            return fallback;
        }
    }

    private static Map<String, Object> chapterJson(Source source, SChapter chapter) {
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("name", chapter.getName() == null ? "" : chapter.getName());
        item.put("url", relative(source, chapter.getUrl()));
        item.put("chapterNumber", safeNumber(chapter.getChapter_number()));
        item.put("scanlator", chapter.getScanlator() == null ? "" : chapter.getScanlator());
        item.put("dateUpload", chapter.getDate_upload());
        return item;
    }

    /**
     * A source may return a fresh SManga and never set its url. Mihon keeps the entry url, and the
     * lateinit getter throws until something sets it, so a missing url fails the whole page.
     */
    private static SManga keepUrl(SManga manga, String requestUrl) {
        if (manga == null) return null;
        boolean unset;
        try {
            String current = manga.getUrl();
            unset = current == null || current.isEmpty();
        } catch (RuntimeException notInitialized) {
            unset = true;
        }
        if (unset) manga.setUrl(requestUrl);
        return manga;
    }

    private static SManga manga(Source source, String url) {
        SManga manga = new SMangaImpl();
        manga.setUrl(relative(source, url));
        manga.setTitle("");
        return manga;
    }

    private static Page page(String reference) {
        if (reference == null || reference.isBlank()) {
            throw new IllegalArgumentException("pageUrl is required");
        }
        String url = "";
        String imageUrl = reference;
        int newline = reference.indexOf('\n');
        if (newline >= 0) {
            url = reference.substring(0, newline);
            imageUrl = reference.substring(newline + 1);
        } else if (!reference.startsWith("http://") && !reference.startsWith("https://")) {
            url = reference;
            imageUrl = null;
        }
        return new Page(0, url, imageUrl, null);
    }

    private static String pageReference(Page page) {
        String url = page.getUrl() == null ? "" : page.getUrl();
        String image = page.getImageUrl() == null ? "" : page.getImageUrl();
        if (!url.isEmpty() && !image.isEmpty()) {
            return url + "\n" + image;
        }
        return image.isEmpty() ? url : image;
    }

    private static String relative(Source source, String url) {
        if (url == null) return "";
        if (source instanceof HttpSource) {
            String base = ((HttpSource) source).getBaseUrl();
            if (base != null && !base.isEmpty() && url.startsWith(base)) {
                String rest = url.substring(base.length());
                return rest.isEmpty() ? "/" : rest;
            }
        }
        return url;
    }

    private static Object safeNumber(float value) {
        return Float.isFinite(value) ? value : null;
    }

    private static List<Object> sourcesJson(List<SourceInfo> sources) {
        List<Object> list = new ArrayList<>();
        for (int i = 0; i < sources.size(); i++) {
            SourceInfo info = sources.get(i);
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("index", i);
            item.put("name", info.name);
            item.put("lang", info.lang);
            item.put("baseUrl", info.baseUrl);
            item.put("supportsLatest", info.supportsLatest);
            list.add(item);
        }
        return list;
    }

    private static final class Installed {
        String packageName;
        String versionName;
        long versionCode;
        String libVersion;
        String signer;
        String contentWarning;
        String factory;
        String apkSha256;
        String apkPath;
        String jarPath;
        int dexClasses;
        String repair;
        List<SourceInfo> sources = new ArrayList<>();
    }

    private static final class SourceInfo {
        String name;
        String stableId;
        String lang;
        String baseUrl;
        boolean supportsLatest;
    }

    private static List<Installed> readIndex(Path work) throws Exception {
        Path file = work.resolve("Extensions").resolve("index.json");
        if (!Files.isRegularFile(file)) {
            return new ArrayList<>();
        }
        JsonElement root = JSON.parseToJsonElement(Files.readString(file, StandardCharsets.UTF_8));
        List<Installed> result = new ArrayList<>();
        boolean metadataChanged = false;
        if (!(root instanceof JsonObject object)) {
            return result;
        }
        JsonElement extensions = object.get("extensions");
        if (!(extensions instanceof JsonArray array)) {
            return result;
        }
        for (JsonElement element : array) {
            if (!(element instanceof JsonObject item)) continue;
            Installed entry = new Installed();
            entry.packageName = string(item, "package");
            entry.versionName = string(item, "versionName");
            entry.versionCode = number(item, "versionCode");
            entry.libVersion = string(item, "libVersion");
            entry.signer = string(item, "signer");
            entry.factory = string(item, "factory");
            entry.apkSha256 = string(item, "apkSha256");
            entry.apkPath = string(item, "apk");
            entry.jarPath = string(item, "jar");
            entry.dexClasses = (int) number(item, "dexClasses");
            entry.repair = string(item, "repair");
            entry.contentWarning = string(item, "contentWarning");
            if (!Set.of("SAFE", "MIXED", "NSFW").contains(entry.contentWarning)) {
                try {
                    Path apk = storedPath(work, entry.apkPath);
                    if (!Files.isRegularFile(apk) && Paths.get(entry.apkPath).isAbsolute()) {
                        apk = work.resolve("Extensions").resolve(entry.packageName)
                                .resolve(Long.toString(entry.versionCode)).resolve("extension.apk");
                    }
                    entry.contentWarning = EngineSupport.inspect(apk, entry.signer).contentWarning;
                    metadataChanged = true;
                } catch (Exception error) {
                    entry.contentWarning = "UNKNOWN";
                }
            }
            JsonElement sources = item.get("sources");
            if (sources instanceof JsonArray sourceArray) {
                for (JsonElement sourceElement : sourceArray) {
                    if (!(sourceElement instanceof JsonObject sourceObject)) continue;
                    SourceInfo source = new SourceInfo();
                    source.name = string(sourceObject, "name");
                    source.lang = string(sourceObject, "lang");
                    source.baseUrl = string(sourceObject, "baseUrl");
                    source.supportsLatest = bool(sourceObject, "supportsLatest");
                    entry.sources.add(source);
                }
            }
            result.add(entry);
        }
        if (metadataChanged) writeIndex(work, result);
        return result;
    }

    private static void writeIndex(Path work, List<Installed> entries) throws Exception {
        StringBuilder json = new StringBuilder();
        json.append("{\"version\":1,\"extensions\":[");
        for (int i = 0; i < entries.size(); i++) {
            Installed entry = entries.get(i);
            if (i > 0) json.append(',');
            json.append("{\"package\":").append(quote(entry.packageName))
                    .append(",\"versionName\":").append(quote(entry.versionName))
                    .append(",\"versionCode\":").append(entry.versionCode)
                    .append(",\"libVersion\":").append(quote(entry.libVersion))
                    .append(",\"signer\":").append(quote(entry.signer))
                    .append(",\"factory\":").append(quote(entry.factory))
                    .append(",\"apkSha256\":").append(quote(entry.apkSha256))
                    .append(",\"apk\":").append(quote(entry.apkPath))
                    .append(",\"jar\":").append(quote(entry.jarPath))
                    .append(",\"dexClasses\":").append(entry.dexClasses)
                    .append(",\"repair\":").append(quote(entry.repair))
                    .append(",\"sources\":[");
            for (int j = 0; j < entry.sources.size(); j++) {
                SourceInfo source = entry.sources.get(j);
                if (j > 0) json.append(',');
                json.append("{\"name\":").append(quote(source.name))
                        .append(",\"lang\":").append(quote(source.lang))
                        .append(",\"baseUrl\":").append(quote(source.baseUrl))
                        .append(",\"supportsLatest\":").append(source.supportsLatest)
                        .append('}');
            }
            json.append("],\"contentWarning\":").append(quote(entry.contentWarning)).append('}');
        }
        json.append("]}");
        Path directory = work.resolve("Extensions");
        Files.createDirectories(directory);
        Path temp = directory.resolve("index.json.tmp");
        Files.writeString(temp, json.toString(), StandardCharsets.UTF_8);
        try {
            Files.move(temp, directory.resolve("index.json"),
                    StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
        } catch (Exception error) {
            Files.move(temp, directory.resolve("index.json"), StandardCopyOption.REPLACE_EXISTING);
        }
    }

    private static String firstSourceId(String json) {
        try {
            JsonObject object = (JsonObject) JSON.parseToJsonElement(json);
            JsonArray sources = (JsonArray) object.get("sources");
            if (sources == null || sources.isEmpty()) return null;
            return string((JsonObject) sources.get(0), "sourceId");
        } catch (Throwable error) {
            return null;
        }
    }

    private static String firstMangaUrl(String json) {
        try {
            JsonObject object = (JsonObject) JSON.parseToJsonElement(json);
            JsonArray mangas = (JsonArray) object.get("mangas");
            return mangas == null || mangas.isEmpty() ? null : string((JsonObject) mangas.get(0), "url");
        } catch (Throwable error) {
            return null;
        }
    }

    private static String firstChapterUrl(String json) {
        try {
            JsonObject object = (JsonObject) JSON.parseToJsonElement(json);
            JsonArray chapters = (JsonArray) object.get("chapters");
            return chapters == null || chapters.isEmpty() ? null : string((JsonObject) chapters.get(0), "url");
        } catch (Throwable error) {
            return null;
        }
    }

    private static String firstPageUrl(String json) {
        try {
            JsonObject object = (JsonObject) JSON.parseToJsonElement(json);
            JsonArray pages = (JsonArray) object.get("pages");
            return pages == null || pages.isEmpty() ? null : string((JsonObject) pages.get(0), "pageUrl");
        } catch (Throwable error) {
            return null;
        }
    }

    private static String jsonString(String json, String key) {
        try {
            return string((JsonObject) JSON.parseToJsonElement(json), key);
        } catch (Throwable error) {
            return "";
        }
    }

    private static Boolean jsonBoolean(String json, String key) {
        try {
            JsonObject object = (JsonObject) JSON.parseToJsonElement(json);
            return bool(object, key);
        } catch (Throwable error) {
            return false;
        }
    }

    private static String string(JsonObject object, String key) {
        JsonElement element = object.get(key);
        return element instanceof JsonPrimitive primitive ? primitive.getContent() : "";
    }

    private static long number(JsonObject object, String key) {
        try {
            return Long.parseLong(string(object, key));
        } catch (NumberFormatException error) {
            return 0;
        }
    }

    private static boolean bool(JsonObject object, String key) {
        return Boolean.parseBoolean(string(object, key));
    }

    private static Map<String, Object> ok() {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        return out;
    }

    private static String error(Throwable error) {
        if (Boolean.getBoolean("youshiki.debug")) error.printStackTrace();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", false);
        out.put("error", describe(error));
        return toJson(out);
    }

    private static String describe(Throwable error) {
        StringBuilder out = new StringBuilder();
        appendThrowable(out, error, 0, new IdentityHashMap<>());
        return out.toString();
    }

    private static void appendThrowable(StringBuilder out, Throwable error, int depth,
                                        IdentityHashMap<Throwable, Boolean> seen) {
        if (error == null || seen.put(error, Boolean.TRUE) != null) return;
        String indent = "  ".repeat(depth);
        out.append(indent).append(error.getClass().getName());
        String message = error.getMessage();
        if (message != null && !message.isBlank()) out.append(": ").append(message);
        if (error instanceof EngineSupport.ExtensionLoadException load) {
            out.append(" [phase=").append(load.phase)
                    .append(", target=").append(load.target)
                    .append(", loader=").append(EngineSupport.describeLoader(load.loader)).append(']');
        }
        for (Throwable suppressed : error.getSuppressed()) {
            out.append("\n").append(indent).append("suppressed:");
            appendThrowable(out, suppressed, depth + 1, seen);
        }
        Throwable cause = error.getCause();
        if (cause != null) {
            out.append("\n").append(indent).append("cause:");
            appendThrowable(out, cause, depth + 1, seen);
        }
    }

    static String toJson(Object value) {
        StringBuilder out = new StringBuilder();
        writeJson(out, value);
        return out.toString();
    }

    private static void writeJson(StringBuilder out, Object value) {
        if (value == null) {
            out.append("null");
        } else if (value instanceof String text) {
            out.append(quote(text));
        } else if (value instanceof Number number) {
            if (number instanceof Double d && !Double.isFinite(d)) out.append("null");
            else if (number instanceof Float f && !Float.isFinite(f)) out.append("null");
            else out.append(number);
        } else if (value instanceof Boolean bool) {
            out.append(bool);
        } else if (value instanceof Map<?, ?> map) {
            out.append('{');
            int index = 0;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (index++ > 0) out.append(',');
                out.append(quote(String.valueOf(entry.getKey()))).append(':');
                writeJson(out, entry.getValue());
            }
            out.append('}');
        } else if (value instanceof Iterable<?> iterable) {
            out.append('[');
            int index = 0;
            for (Object item : iterable) {
                if (index++ > 0) out.append(',');
                writeJson(out, item);
            }
            out.append(']');
        } else {
            out.append(quote(String.valueOf(value)));
        }
    }

    private static String quote(String text) {
        StringBuilder out = new StringBuilder(text.length() + 8);
        out.append('"');
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\n' -> out.append("\\n");
                case '\r' -> out.append("\\r");
                case '\t' -> out.append("\\t");
                default -> {
                    if (c < 0x20) out.append(String.format("\\u%04x", (int) c));
                    else out.append(c);
                }
            }
        }
        return out.append('"').toString();
    }
}
