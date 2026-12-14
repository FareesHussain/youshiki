package dev.youshiki.compat;

import android.app.Application;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import app.youshiki.DexRepair;
import com.android.apksig.ApkVerifier;
import com.googlecode.d2j.dex.Dex2jar;
import com.googlecode.d2j.reader.MultiDexFileReader;
import com.googlecode.dex2jar.tools.BaksmaliBaseDexExceptionHandler;
import eu.kanade.tachiyomi.network.NetworkHelper;
import eu.kanade.tachiyomi.source.Source;
import eu.kanade.tachiyomi.source.SourceFactory;
import eu.kanade.tachiyomi.source.model.FilterList;
import eu.kanade.tachiyomi.source.model.MangasPage;
import eu.kanade.tachiyomi.source.model.Page;
import eu.kanade.tachiyomi.source.model.SChapter;
import eu.kanade.tachiyomi.source.model.SManga;
import eu.kanade.tachiyomi.source.model.SMangaUpdate;
import eu.kanade.tachiyomi.source.online.HttpSource;
import kotlin.Unit;
import kotlin.coroutines.Continuation;
import kotlin.coroutines.EmptyCoroutineContext;
import kotlinx.coroutines.BuildersKt;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonKt;
import kotlinx.serialization.protobuf.ProtoBuf;
import net.dongliu.apk.parser.ApkFile;
import net.dongliu.apk.parser.bean.ApkMeta;
import net.dongliu.apk.parser.bean.UseFeature;
import okhttp3.Cookie;
import okhttp3.Headers;
import okhttp3.Response;
import suwayomi.tachidesk.manga.impl.util.AndroidManifestParser;
import uy.kohesive.injekt.InjektKt;
import uy.kohesive.injekt.api.InjektRegistrar;
import uy.kohesive.injekt.api.InjektScope;
import uy.kohesive.injekt.api.TypeReference;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.NoSuchElementException;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/**
 * Desktop reference runner for one unchanged Tachiyomi/Keiyoushi APK.
 *
 * <p>It verifies the APK signature, parses the binary manifest, converts every
 * classes*.dex with dex2jar, repairs the R8 constructor-merge defect, merges
 * assets, loads the declared Source or SourceFactory, and runs
 * search -> details -> chapters -> pages -> image. It prints request headers
 * and cookies. It is a desktop harness, not a product UI and not an iOS shim.</p>
 */
@SuppressWarnings({"unchecked", "rawtypes"})
public final class CompatHarness {
    private static final String DEFAULT_WORK = "engine/compat/work";
    private static final String DEFAULT_SIGNER =
            "9add655a78e96c4ec7a53ef89dccb557cb5d767489fac5e785d671a5a75d4da2";

    private static final Json JSON = JsonKt.Json(Json.Default, builder -> {
        builder.setIgnoreUnknownKeys(true);
        builder.setExplicitNulls(false);
        return Unit.INSTANCE;
    });

    private CompatHarness() {}

    public static void main(String[] args) {
        int code = run(args);
        if (code != 0) {
            System.exit(code);
        }
    }

    private static int run(String[] args) {
        Options options;
        try {
            options = Options.parse(args);
        } catch (IllegalArgumentException e) {
            System.err.println("[compat] " + e.getMessage());
            System.err.println(Options.usage());
            return 64;
        }
        if (options.help) {
            System.out.println(Options.usage());
            return 0;
        }

        long started = System.currentTimeMillis();
        Map<String, Object> report = new LinkedHashMap<>();
        report.put("ok", false);
        report.put("harness", "desktop-jvm-compat");
        report.put("api", "Tachiyomi extensions-lib 1.6");
        Path work = Paths.get(options.work);
        Path jsonPath = options.json == null ? work.resolve("report.json") : Paths.get(options.json);
        try {
            Files.createDirectories(work);
            runFixture(options, work, report);
            report.put("ok", true);
            return 0;
        } catch (Throwable t) {
            report.put("error", t.toString());
            System.err.println("[compat] FAILED: " + t);
            t.printStackTrace(System.err);
            return 1;
        } finally {
            report.put("durationMs", System.currentTimeMillis() - started);
            try {
                Files.createDirectories(jsonPath.toAbsolutePath().getParent());
                Files.writeString(jsonPath, toJson(report, 0), StandardCharsets.UTF_8);
                System.out.println("[compat] report=" + jsonPath.toAbsolutePath());
            } catch (Throwable t) {
                System.err.println("[compat] could not write report: " + t);
            }
        }
    }

    private static void runFixture(Options options, Path work, Map<String, Object> report)
            throws Exception {
        Path apk = Paths.get(options.apk).toAbsolutePath();
        if (!Files.isRegularFile(apk)) {
            throw new IllegalArgumentException("APK not found: " + apk);
        }
        byte[] apkBytes = Files.readAllBytes(apk);
        String apkSha = sha256Hex(apkBytes);
        System.out.println("[compat] apk=" + apk);
        System.out.println("[compat] apkSha256=" + apkSha + " bytes=" + apkBytes.length);

        ApkMeta meta;
        String manifestXml;
        try (ApkFile apkFile = new ApkFile(apk.toFile())) {
            manifestXml = apkFile.getManifestXml();
            meta = apkFile.getApkMeta();
        }

        int minSdk = parseInt(meta.getMinSdkVersion(), 21);
        int targetSdk = parseInt(meta.getTargetSdkVersion(), minSdk);
        String factory = null;
        String extensionLib = null;
        String contentWarning = null;
        AndroidManifestParser.AndroidManifest parsed =
                (AndroidManifestParser.AndroidManifest) AndroidManifestParser.INSTANCE.parse(
                        new ByteArrayInputStream(manifestXml.getBytes(StandardCharsets.UTF_8)));
        if (parsed.getApplication() != null && parsed.getApplication().getMetaData() != null) {
            for (AndroidManifestParser.MetaData data : parsed.getApplication().getMetaData()) {
                if ("tachiyomi.extension.class".equals(data.getName())
                        || "tachiyomi.extension.factory".equals(data.getName())) {
                    factory = data.getValue();
                } else if ("tachiyomix.extensionLib".equals(data.getName())) {
                    extensionLib = data.getValue();
                } else if ("tachiyomix.contentWarning".equals(data.getName())) {
                    contentWarning = data.getValue();
                }
            }
        }
        boolean hasExtensionFeature = false;
        if (meta.getUsesFeatures() != null) {
            for (UseFeature feature : meta.getUsesFeatures()) {
                if ("tachiyomi.extension".equals(feature.getName())) {
                    hasExtensionFeature = true;
                }
            }
        }
        if (factory == null || factory.isBlank()) {
            throw new IllegalStateException("APK has no tachiyomi.extension.class metadata");
        }
        if (!hasExtensionFeature) {
            throw new IllegalStateException("APK does not declare uses-feature tachiyomi.extension");
        }
        System.out.println("[compat] package=" + meta.getPackageName()
                + " version=" + meta.getVersionName() + " code=" + meta.getVersionCode()
                + " minSdk=" + minSdk + " targetSdk=" + targetSdk
                + " factory=" + factory + " extensionLib=" + extensionLib
                + " contentWarning=" + contentWarning);

        // Signature first. Do not convert or load an unverified APK.
        ApkVerifier.Result verified = new ApkVerifier.Builder(apk.toFile())
                .setMinCheckedPlatformVersion(minSdk)
                .build()
                .verify();
        if (!verified.isVerified()) {
            throw new SecurityException("APK signature is not valid: " + verified.getAllErrors());
        }
        List<String> signerHashes = new ArrayList<>();
        for (java.security.cert.X509Certificate certificate : verified.getSignerCertificates()) {
            signerHashes.add(sha256Hex(certificate.getEncoded()));
        }
        if (signerHashes.isEmpty()) {
            throw new SecurityException("APK signature has no signer certificate");
        }
        String expected = options.expectSigner == null ? DEFAULT_SIGNER : options.expectSigner;
        if (expected != null && !signerHashes.contains(expected.toLowerCase())) {
            throw new SecurityException("APK signer mismatch: expected " + expected + " got " + signerHashes);
        }
        List<String> schemes = new ArrayList<>();
        if (verified.isVerifiedUsingV1Scheme()) schemes.add("v1");
        if (verified.isVerifiedUsingV2Scheme()) schemes.add("v2");
        if (verified.isVerifiedUsingV3Scheme()) schemes.add("v3");
        System.out.println("[compat] signature verified schemes=" + schemes
                + " signerSha256=" + signerHashes.get(0));

        Map<String, Object> apkReport = new LinkedHashMap<>();
        apkReport.put("path", apk.toString());
        apkReport.put("sha256", apkSha);
        apkReport.put("bytes", apkBytes.length);
        apkReport.put("package", meta.getPackageName());
        apkReport.put("versionName", meta.getVersionName());
        apkReport.put("versionCode", meta.getVersionCode());
        apkReport.put("minSdk", minSdk);
        apkReport.put("targetSdk", targetSdk);
        apkReport.put("factory", factory);
        apkReport.put("extensionLib", extensionLib);
        apkReport.put("contentWarning", contentWarning);
        apkReport.put("signatureSchemes", schemes);
        apkReport.put("signerSha256", signerHashes);
        report.put("apk", apkReport);

        // Every classes*.dex, in order.
        List<byte[]> dexFiles = new ArrayList<>();
        try (ZipFile zip = new ZipFile(apk.toFile())) {
            @SuppressWarnings("unchecked")
            List<ZipEntry> entries = Collections.list((java.util.Enumeration<ZipEntry>) (java.util.Enumeration<?>) zip.entries());
            entries.sort(Comparator.comparingInt(e -> dexIndex(e.getName())));
            for (ZipEntry entry : entries) {
                if (dexIndex(entry.getName()) >= 0) {
                    try (InputStream in = zip.getInputStream(entry)) {
                        dexFiles.add(in.readAllBytes());
                    }
                }
            }
        }
        if (dexFiles.isEmpty()) {
            throw new IllegalStateException("APK has no classes*.dex");
        }

        Path dexJar = work.resolve("dex2jar.jar");
        Path mergedJar = work.resolve("merged.jar");
        Path extensionJar = work.resolve("extension.jar");
        var reader = MultiDexFileReader.open(apkBytes);
        BaksmaliBaseDexExceptionHandler handler = new BaksmaliBaseDexExceptionHandler();
        Dex2jar.from(reader)
                .withExceptionHandler(handler)
                .reUseReg(false)
                .topoLogicalSort()
                .skipDebug(true)
                .optimizeSynchronized(false)
                .printIR(false)
                .noCode(false)
                .skipExceptions(false)
                .dontSanitizeNames(true)
                .computeFrames(true)
                .to(dexJar);
        if (handler.hasException()) {
            throw new IllegalStateException("dex2jar reported translation errors; see converted dump");
        }
        int dexClasses = reader.getClassNames().size();
        mergeApkResources(apk, dexJar, mergedJar);
        DexRepair.Stats repair = DexRepair.apply(mergedJar, dexFiles, extensionJar);
        String apkShaAfter = sha256Hex(Files.readAllBytes(apk));
        if (!apkSha.equals(apkShaAfter)) {
            throw new IllegalStateException("APK changed during conversion: " + apkSha + " -> " + apkShaAfter);
        }
        String jarSha = sha256Hex(Files.readAllBytes(extensionJar));
        apkReport.put("sha256After", apkShaAfter);
        System.out.println("[compat] apkSha256After=" + apkShaAfter);
        System.out.println("[compat] dexClasses=" + dexClasses + " dex2jar=" + dexJar
                + " extensionJar=" + extensionJar + " jarSha256=" + jarSha);
        System.out.println("[compat] repair " + repair);

        Map<String, Object> conversion = new LinkedHashMap<>();
        conversion.put("dexClasses", dexClasses);
        conversion.put("dex2jarVersion", "2.4.38");
        conversion.put("repair", repair.toString());
        conversion.put("jarSha256", jarSha);
        conversion.put("jarBytes", Files.size(extensionJar));
        report.put("conversion", conversion);

        // Runtime wiring. This is deliberately smaller than the Suwayomi server:
        // Context, prefs, NetworkHelper, Json, ProtoBuf. No Koin, database, or HTTP server.
        File runtimeRoot = work.resolve("runtime").toFile();
        HarnessContext context = new HarnessContext(runtimeRoot);
        if (!options.prefs.isEmpty()) {
            context.seedPreferences(options.prefs);
        }
        Application application = new Application();
        application.attach(context);
        application.onCreate();
        NetworkHelper network = new NetworkHelper(context);
        InjektKt.setInjekt(new InjektScope(new HarnessRegistrar(application, network)));

        try (URLClassLoader loader = new URLClassLoader(
                new URL[]{extensionJar.toUri().toURL()}, CompatHarness.class.getClassLoader())) {
            String factoryName = factory.startsWith(".")
                    ? meta.getPackageName() + factory
                    : factory;
            Class<?> factoryClass = Class.forName(factoryName, true, loader);
            Object factoryInstance = factoryClass.getDeclaredConstructor().newInstance();
            List<Source> sources;
            if (factoryInstance instanceof SourceFactory) {
                sources = ((SourceFactory) factoryInstance).createSources();
            } else if (factoryInstance instanceof Source) {
                sources = List.of((Source) factoryInstance);
            } else {
                throw new IllegalStateException(factory + " is neither Source nor SourceFactory");
            }
            if (sources.isEmpty()) {
                throw new IllegalStateException("factory returned no sources");
            }

            List<Map<String, Object>> sourceReports = new ArrayList<>();
            for (Source source : sources) {
                Map<String, Object> sourceReport = new LinkedHashMap<>();
                sourceReport.put("class", source.getClass().getName());
                sourceReport.put("name", source.getName());
                sourceReport.put("lang", source.getLang());
                sourceReport.put("id", source.getId());
                if (source instanceof HttpSource) {
                    sourceReport.put("baseUrl", ((HttpSource) source).getBaseUrl());
                }
                sourceReports.add(sourceReport);
                System.out.println("[compat] source name=" + source.getName()
                        + " lang=" + source.getLang() + " id=" + source.getId()
                        + " class=" + source.getClass().getName());
            }
            report.put("sources", sourceReports);

            Source source = chooseSource(sources, options);
            if (!options.prefs.isEmpty()) {
                System.out.println("[compat] prefs=" + options.prefs.keySet());
            }

            FilterList filters = new FilterList();
            try {
                FilterList fromSource = source.getFilterList();
                if (fromSource != null && !fromSource.isEmpty()) {
                    filters = fromSource;
                }
                System.out.println("[compat] filterList=" + filters);
            } catch (Throwable t) {
                System.out.println("[compat] getFilterList failed (continuing with empty filters): " + t);
            }

            FilterList chosenFilters = filters;
            String query = options.query;
            MangasPage page = (MangasPage) BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> source.getSearchManga(1, query, chosenFilters, (Continuation) continuation));
            List<String> titles = new ArrayList<>();
            for (SManga manga : page.getMangas()) {
                titles.add(manga.getTitle() + " | " + manga.getUrl());
            }
            System.out.println("[compat] search count=" + page.getMangas().size()
                    + " hasNext=" + page.getHasNextPage());
            for (String title : titles.subList(0, Math.min(8, titles.size()))) {
                System.out.println("[compat] manga " + title);
            }
            if (page.getMangas().isEmpty()) {
                throw new IllegalStateException("search returned no manga: " + options.query);
            }
            Map<String, Object> searchReport = new LinkedHashMap<>();
            searchReport.put("query", options.query);
            searchReport.put("count", page.getMangas().size());
            searchReport.put("hasNextPage", page.getHasNextPage());
            searchReport.put("first", titles.subList(0, Math.min(10, titles.size())));
            report.put("search", searchReport);

            SManga manga = null;
            SMangaUpdate update = null;
            int emptyResults = 0;
            for (SManga candidate : page.getMangas()) {
                SMangaUpdate candidateUpdate = (SMangaUpdate) BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE,
                        (scope, continuation) -> source.getMangaUpdate(
                                candidate, Collections.emptyList(), true, true, (Continuation) continuation));
                if (!candidateUpdate.getChapters().isEmpty()) {
                    manga = candidate;
                    update = candidateUpdate;
                    break;
                }
                emptyResults++;
            }
            if (manga == null) {
                SManga fallback = page.getMangas().get(0);
                update = (SMangaUpdate) BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE,
                        (scope, continuation) -> source.getMangaUpdate(
                                fallback, Collections.emptyList(), true, true, (Continuation) continuation));
                manga = fallback;
            }
            System.out.println("[compat] emptyChaptersResults=" + emptyResults);
            SManga details = update.getManga();
            // A source may return a fresh SManga with no url. Mihon keeps the entry url, and the
            // lateinit getter throws until one is set.
            String requestUrl;
            try {
                requestUrl = manga.getUrl();
            } catch (RuntimeException notInitialized) {
                requestUrl = "";
            }
            keepUrl(details, requestUrl);
            String title = safeText(details::getTitle);
            String author = safeText(details::getAuthor);
            String artist = safeText(details::getArtist);
            String genres = safeText(details::getGenre);
            String description = safeText(details::getDescription);
            System.out.println("[compat] details title=" + title
                    + " author=" + author + " artist=" + artist
                    + " status=" + details.getStatus() + " genres=" + genres);
            System.out.println("[compat] chapters=" + update.getChapters().size());
            Map<String, Object> detailReport = new LinkedHashMap<>();
            detailReport.put("title", title);
            detailReport.put("url", safeText(details::getUrl));
            detailReport.put("author", author);
            detailReport.put("artist", artist);
            detailReport.put("status", details.getStatus());
            detailReport.put("genres", genres);
            detailReport.put("description", description);
            report.put("details", detailReport);

            List<Map<String, Object>> chapterReports = new ArrayList<>();
            for (SChapter chapter : update.getChapters()) {
                if (chapterReports.size() >= 10) {
                    break;
                }
                Map<String, Object> chapterReport = new LinkedHashMap<>();
                chapterReport.put("name", chapter.getName());
                chapterReport.put("url", chapter.getUrl());
                chapterReport.put("number", chapter.getChapter_number());
                chapterReport.put("dateUpload", chapter.getDate_upload());
                chapterReports.add(chapterReport);
                System.out.println("[compat] chapter " + chapter.getName()
                        + " url=" + chapter.getUrl());
            }
            Map<String, Object> chaptersReport = new LinkedHashMap<>();
            chaptersReport.put("count", update.getChapters().size());
            chaptersReport.put("first", chapterReports);
            report.put("chapters", chaptersReport);

            if (update.getChapters().isEmpty()) {
                throw new IllegalStateException("source returned no chapters");
            }
            int start = options.chapterIndex >= 0 ? options.chapterIndex : 0;
            int limit = Math.min(update.getChapters().size(), start + options.maxChapters);
            List<Page> pages = null;
            SChapter selected = null;
            Throwable pageError = null;
            for (int i = start; i < limit; i++) {
                SChapter chapter = update.getChapters().get(i);
                try {
                    @SuppressWarnings("unchecked")
                    List<Page> candidate = (List<Page>) BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE,
                            (scope, continuation) -> source.getPageList(chapter, (Continuation) continuation));
                    if (!candidate.isEmpty()) {
                        pages = candidate;
                        selected = chapter;
                        break;
                    }
                } catch (Throwable t) {
                    pageError = t;
                    System.out.println("[compat] pages[" + i + "] failed: " + t);
                }
            }
            if (pages == null || pages.isEmpty()) {
                throw new IllegalStateException("no chapter returned pages"
                        + (pageError == null ? "" : ": " + pageError));
            }
            System.out.println("[compat] pages=" + pages.size()
                    + " chapter=" + selected.getName());
            List<Map<String, Object>> pageReports = new ArrayList<>();
            for (Page pageItem : pages) {
                Map<String, Object> pageReport = new LinkedHashMap<>();
                pageReport.put("index", pageItem.getIndex());
                pageReport.put("url", pageItem.getUrl());
                pageReport.put("imageUrl", pageItem.getImageUrl());
                pageReports.add(pageReport);
                if (pageReports.size() <= 5) {
                    System.out.println("[compat] page index=" + pageItem.getIndex()
                            + " image=" + pageItem.getImageUrl());
                }
            }
            Map<String, Object> pagesReport = new LinkedHashMap<>();
            pagesReport.put("chapter", selected.getName());
            pagesReport.put("count", pages.size());
            pagesReport.put("first", pageReports);
            report.put("pages", pagesReport);

            Page firstPage = pages.get(0);
            if (!(source instanceof HttpSource)) {
                throw new IllegalStateException("image call requires HttpSource");
            }
            HttpSource httpSource = (HttpSource) source;
            Response response = (Response) BuildersKt.runBlocking(EmptyCoroutineContext.INSTANCE,
                    (scope, continuation) -> httpSource.getImage(firstPage, (Continuation) continuation));
            try (response) {
                byte[] image = response.body().bytes();
                if (image.length < 12) {
                    throw new IllegalStateException("image body too small: " + image.length);
                }
                String magicHex = java.util.HexFormat.of().formatHex(java.util.Arrays.copyOf(image, 4));
                if (!(magicHex.startsWith("ffd8ff") || magicHex.equals("89504e47")
                        || magicHex.equals("47494638") || magicHex.equals("52494646"))) {
                    throw new IllegalStateException("image body is not JPEG/PNG/GIF/WebP: " + magicHex);
                }
                Path imagePath = work.resolve("image.bin");
                Files.write(imagePath, image);
                System.out.println("[compat] image status=" + response.code()
                        + " url=" + response.request().url());
                System.out.println("[compat] image request headers:\n" + headersText(response.request().headers()));
                System.out.println("[compat] image response headers:\n" + headersText(response.headers()));
                System.out.println("[compat] image bytes=" + image.length
                        + " sha256=" + sha256Hex(image) + " path=" + imagePath);
                System.out.println("[compat] cookies=" + cookiesText(network.getCookieStore().getStoredCookies()));

                Map<String, Object> imageReport = new LinkedHashMap<>();
                imageReport.put("status", response.code());
                imageReport.put("url", response.request().url().toString());
                imageReport.put("bytes", image.length);
                imageReport.put("sha256", sha256Hex(image));
                imageReport.put("path", imagePath.toString());
                imageReport.put("requestHeaders", headerLines(response.request().headers()));
                imageReport.put("responseHeaders", headerLines(response.headers()));
                imageReport.put("setCookie", response.headers("set-cookie"));
                report.put("image", imageReport);
            }
            List<String> cookies = new ArrayList<>();
            for (Cookie cookie : network.getCookieStore().getStoredCookies()) {
                cookies.add(cookie.name() + "=" + cookie.value()
                        + "; domain=" + cookie.domain() + "; path=" + cookie.path()
                        + "; expiresAt=" + cookie.expiresAt());
            }
            report.put("cookies", cookies);
        }
    }

    private static Source chooseSource(List<Source> sources, Options options) {
        if (options.sourceIndex >= 0) {
            if (options.sourceIndex >= sources.size()) {
                throw new IllegalArgumentException("source-index out of range: " + options.sourceIndex);
            }
            return sources.get(options.sourceIndex);
        }
        for (Source source : sources) {
            if (options.lang.equals(source.getLang())) {
                return source;
            }
        }
        return sources.get(0);
    }

    private static void mergeApkResources(Path apk, Path dexJar, Path mergedJar) throws IOException {
        try (ZipFile apkZip = new ZipFile(apk.toFile());
             ZipFile dexZip = new ZipFile(dexJar.toFile());
             ZipOutputStream out = new ZipOutputStream(Files.newOutputStream(mergedJar))) {
            Set<String> seen = new HashSet<>();
            for (ZipEntry entry : Collections.list(dexZip.entries())) {
                if (entry.isDirectory()) {
                    continue;
                }
                out.putNextEntry(new ZipEntry(entry.getName()));
                try (InputStream in = dexZip.getInputStream(entry)) {
                    in.transferTo(out);
                }
                out.closeEntry();
                seen.add(entry.getName());
            }
            for (ZipEntry entry : Collections.list(apkZip.entries())) {
                if (entry.isDirectory()) {
                    continue;
                }
                String name = entry.getName();
                if (shouldSkipApkEntry(name) || seen.contains(name)) {
                    continue;
                }
                out.putNextEntry(new ZipEntry(name));
                try (InputStream in = apkZip.getInputStream(entry)) {
                    in.transferTo(out);
                }
                out.closeEntry();
            }
        }
    }

    private static boolean shouldSkipApkEntry(String name) {
        if (name.equals("AndroidManifest.xml") || name.equals("resources.arsc")) {
            return true;
        }
        if (dexIndex(name) >= 0) {
            return true;
        }
        if (name.equals("META-INF/MANIFEST.MF")) {
            return true;
        }
        return name.endsWith(".RSA") || name.endsWith(".DSA") || name.endsWith(".SF");
    }

    private static int dexIndex(String name) {
        if (name.equals("classes.dex")) {
            return 1;
        }
        Matcher matcher = Pattern.compile("classes(\\d+)\\.dex").matcher(name);
        if (matcher.matches()) {
            return Integer.parseInt(matcher.group(1));
        }
        return -1;
    }

    private static int parseInt(String value, int fallback) {
        if (value == null) {
            return fallback;
        }
        try {
            return Integer.parseInt(value);
        } catch (NumberFormatException e) {
            return fallback;
        }
    }

    private static String cookiesText(List<Cookie> cookies) {
        if (cookies.isEmpty()) {
            return "[]";
        }
        StringBuilder builder = new StringBuilder();
        for (Cookie cookie : cookies) {
            if (builder.length() > 0) {
                builder.append(", ");
            }
            builder.append(cookie.name()).append('=').append(cookie.value())
                    .append(" domain=").append(cookie.domain())
                    .append(" path=").append(cookie.path());
        }
        return builder.toString();
    }

    private static String headersText(Headers headers) {
        return String.join("\n", headerLines(headers));
    }

    private static List<String> headerLines(Headers headers) {
        List<String> lines = new ArrayList<>();
        for (int i = 0; i < headers.size(); i++) {
            lines.add(headers.name(i) + ": " + headers.value(i));
        }
        return lines;
    }

    private static String sha256Hex(byte[] bytes) throws Exception {
        return java.util.HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }

    private static String toJson(Object value, int indent) {
        String pad = "  ".repeat(indent);
        String childPad = "  ".repeat(indent + 1);
        if (value == null) {
            return "null";
        }
        if (value instanceof String text) {
            return "\"" + escape(text) + "\"";
        }
        if (value instanceof Number || value instanceof Boolean) {
            return String.valueOf(value);
        }
        if (value instanceof Map<?, ?> map) {
            if (map.isEmpty()) {
                return "{}";
            }
            StringBuilder builder = new StringBuilder("{\n");
            int index = 0;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                builder.append(childPad)
                        .append('"').append(escape(String.valueOf(entry.getKey()))).append("\": ")
                        .append(toJson(entry.getValue(), indent + 1));
                if (++index < map.size()) {
                    builder.append(',');
                }
                builder.append('\n');
            }
            return builder.append(pad).append('}').toString();
        }
        if (value instanceof Iterable<?> iterable) {
            List<Object> list = new ArrayList<>();
            iterable.forEach(list::add);
            if (list.isEmpty()) {
                return "[]";
            }
            StringBuilder builder = new StringBuilder("[\n");
            for (int i = 0; i < list.size(); i++) {
                builder.append(childPad).append(toJson(list.get(i), indent + 1));
                if (i + 1 < list.size()) {
                    builder.append(',');
                }
                builder.append('\n');
            }
            return builder.append(pad).append(']').toString();
        }
        return "\"" + escape(String.valueOf(value)) + "\"";
    }

    private static String escape(String text) {
        StringBuilder builder = new StringBuilder(text.length() + 8);
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            switch (c) {
                case '"' -> builder.append("\\\"");
                case '\\' -> builder.append("\\\\");
                case '\n' -> builder.append("\\n");
                case '\r' -> builder.append("\\r");
                case '\t' -> builder.append("\\t");
                default -> {
                    if (c < 0x20) {
                        builder.append(String.format("\\u%04x", (int) c));
                    } else {
                        builder.append(c);
                    }
                }
            }
        }
        return builder.toString();
    }

    private static final class Options {
        String apk;
        String work = DEFAULT_WORK;
        String query;
        String lang = "en";
        String json;
        String expectSigner = DEFAULT_SIGNER;
        int sourceIndex = -1;
        int chapterIndex = -1;
        int maxChapters = 8;
        final Map<String, String> prefs = new LinkedHashMap<>();
        boolean help;

        static Options parse(String[] args) {
            Options options = new Options();
            for (int i = 0; i < args.length; i++) {
                String arg = args[i];
                switch (arg) {
                    case "--apk" -> options.apk = requireValue(args, ++i);
                    case "--work" -> options.work = requireValue(args, ++i);
                    case "--query" -> options.query = requireValue(args, ++i);
                    case "--lang" -> options.lang = requireValue(args, ++i);
                    case "--json" -> options.json = requireValue(args, ++i);
                    case "--expect-signer" -> options.expectSigner = requireValue(args, ++i);
                    case "--source-index" -> options.sourceIndex = Integer.parseInt(requireValue(args, ++i));
                    case "--chapter-index" -> options.chapterIndex = Integer.parseInt(requireValue(args, ++i));
                    case "--max-chapters" -> options.maxChapters = Integer.parseInt(requireValue(args, ++i));
                    case "--pref" -> {
                        String pair = requireValue(args, ++i);
                        int equals = pair.indexOf('=');
                        if (equals <= 0) {
                            throw new IllegalArgumentException("--pref needs key=value, got: " + pair);
                        }
                        options.prefs.put(pair.substring(0, equals), pair.substring(equals + 1));
                    }
                    case "--help", "-h" -> options.help = true;
                    default -> throw new IllegalArgumentException("unknown argument: " + arg);
                }
            }
            if (!options.help && (options.apk == null || options.query == null)) {
                throw new IllegalArgumentException("--apk and --query are required");
            }
            return options;
        }

        static String requireValue(String[] args, int index) {
            if (index >= args.length) {
                throw new IllegalArgumentException("missing value after " + args[index - 1]);
            }
            return args[index];
        }

        static String usage() {
            return """
                    Usage: CompatHarness --apk <file> --query <text> [options]

                    Required:
                      --apk <file>              Unchanged Tachiyomi/Keiyoushi APK.
                      --query <text>            Search query.

                    Options:
                      --work <dir>              Work directory. Default: engine/compat/work
                      --lang <code>             Source language. Default: en
                      --source-index <n>        Pick a source by index. Default: first matching language.
                      --chapter-index <n>       Start chapter index. Default: 0
                      --max-chapters <n>        Chapters to try for pages. Default: 8
                      --pref <key=value>        Source preference before the run. Repeatable.
                      --expect-signer <sha256>  Required signer certificate SHA-256.
                                                Default: Keiyoushi repo signing key.
                      --json <file>             Report path. Default: <work>/report.json
                      -h, --help                Show this help.
                    """;
        }
    }

    private static final class InMemoryPreferences implements SharedPreferences {
        private final Map<String, Object> values = new HashMap<>();

        @Override
        public Map<String, ?> getAll() {
            return new HashMap<>(values);
        }

        @Override
        public String getString(String key, String defValue) {
            Object value = values.get(key);
            return value instanceof String ? (String) value : defValue;
        }

        @Override
        @SuppressWarnings("unchecked")
        public Set<String> getStringSet(String key, Set<String> defValues) {
            Object value = values.get(key);
            return value instanceof Set ? (Set<String>) value : defValues;
        }

        @Override
        public int getInt(String key, int defValue) {
            Object value = values.get(key);
            return value instanceof Integer ? (Integer) value : defValue;
        }

        @Override
        public long getLong(String key, long defValue) {
            Object value = values.get(key);
            return value instanceof Long ? (Long) value : defValue;
        }

        @Override
        public float getFloat(String key, float defValue) {
            Object value = values.get(key);
            return value instanceof Float ? (Float) value : defValue;
        }

        @Override
        public boolean getBoolean(String key, boolean defValue) {
            Object value = values.get(key);
            return value instanceof Boolean ? (Boolean) value : defValue;
        }

        @Override
        public boolean contains(String key) {
            return values.containsKey(key);
        }

        @Override
        public Editor edit() {
            return new Editor() {
                private final Map<String, Object> pending = new HashMap<>();
                private final Set<String> removed = new HashSet<>();
                private boolean clear;

                @Override
                public Editor putString(String key, String value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor putStringSet(String key, Set<String> value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor putInt(String key, int value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor putLong(String key, long value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor putFloat(String key, float value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor putBoolean(String key, boolean value) {
                    pending.put(key, value);
                    return this;
                }

                @Override
                public Editor remove(String key) {
                    removed.add(key);
                    return this;
                }

                @Override
                public Editor clear() {
                    clear = true;
                    return this;
                }

                @Override
                public boolean commit() {
                    apply();
                    return true;
                }

                @Override
                public void apply() {
                    if (clear) {
                        values.clear();
                    }
                    for (String key : removed) {
                        values.remove(key);
                    }
                    values.putAll(pending);
                }
            };
        }

        @Override
        public void registerOnSharedPreferenceChangeListener(OnSharedPreferenceChangeListener listener) {
        }

        @Override
        public void unregisterOnSharedPreferenceChangeListener(OnSharedPreferenceChangeListener listener) {
        }
    }

    private static final class HarnessContext extends ContextWrapper {
        private final File root;
        private final Map<String, SharedPreferences> preferences = new HashMap<>();

        /// Values written into a store the moment it is created.
        /// A 1.4 extension reads "source_<id>" in its constructor, before any caller can write.
        private Map<String, String> seed = Map.of();

        void seedPreferences(Map<String, String> values) {
            seed = Map.copyOf(values);
        }

        HarnessContext(File root) {
            super(null);
            this.root = root;
            root.mkdirs();
        }

        @Override
        public Context getApplicationContext() {
            return this;
        }

        @Override
        public SharedPreferences getSharedPreferences(String name, int mode) {
            return preferences.computeIfAbsent(name, ignored -> {
                InMemoryPreferences store = new InMemoryPreferences();
                if (!seed.isEmpty()) {
                    SharedPreferences.Editor editor = store.edit();
                    seed.forEach(editor::putString);
                    editor.apply();
                }
                return store;
            });
        }

        @Override
        public File getCacheDir() {
            File directory = new File(root, "cache");
            directory.mkdirs();
            return directory;
        }

        @Override
        public File getFilesDir() {
            File directory = new File(root, "files");
            directory.mkdirs();
            return directory;
        }

        @Override
        public File getDir(String name, int mode) {
            File directory = new File(root, name);
            directory.mkdirs();
            return directory;
        }

        @Override
        public File getDatabasePath(String name) {
            return new File(root, name);
        }

        @Override
        public File getExternalFilesDir(String type) {
            File directory = new File(root, "external" + (type == null ? "" : File.separator + type));
            directory.mkdirs();
            return directory;
        }

        @Override
        public File getExternalCacheDir() {
            File directory = new File(root, "external-cache");
            directory.mkdirs();
            return directory;
        }

        @Override
        public String getPackageName() {
            return "dev.youshiki.compat";
        }

        @Override
        public ApplicationInfo getApplicationInfo() {
            ApplicationInfo info = new ApplicationInfo();
            info.packageName = "dev.youshiki.compat";
            info.flags = ApplicationInfo.FLAG_DEBUGGABLE;
            return info;
        }

        @Override
        public ClassLoader getClassLoader() {
            return CompatHarness.class.getClassLoader();
        }

        @Override
        public FileInputStream openFileInput(String name) throws java.io.FileNotFoundException {
            return new FileInputStream(new File(getFilesDir(), name));
        }

        @Override
        public FileOutputStream openFileOutput(String name, int mode) throws java.io.FileNotFoundException {
            return new FileOutputStream(new File(getFilesDir(), name));
        }

        @Override
        public File getFileStreamPath(String name) {
            return new File(getFilesDir(), name);
        }
    }

    private static final class HarnessRegistrar implements InjektRegistrar {
        private final Application application;
        private final NetworkHelper networkHelper;

        HarnessRegistrar(Application application, NetworkHelper networkHelper) {
            this.application = application;
            this.networkHelper = networkHelper;
        }

        private Object find(java.lang.reflect.Type type) {
            String name = type.getTypeName();
            if ("android.app.Application".equals(name)) {
                return application;
            }
            if ("android.content.Context".equals(name)) {
                return application;
            }
            if ("eu.kanade.tachiyomi.network.NetworkHelper".equals(name)) {
                return networkHelper;
            }
            if ("kotlinx.serialization.json.Json".equals(name)) {
                return JSON;
            }
            if ("kotlinx.serialization.protobuf.ProtoBuf".equals(name)) {
                return ProtoBuf.Default;
            }
            return null;
        }

        @Override
        public <T> boolean hasFactory(TypeReference<T> reference) {
            return find(reference.getType()) != null;
        }

        @Override
        @SuppressWarnings("unchecked")
        public <R> R getInstance(java.lang.reflect.Type type) {
            Object value = find(type);
            if (value == null) {
                throw new NoSuchElementException(type.getTypeName());
            }
            return (R) value;
        }

        @Override
        @SuppressWarnings("unchecked")
        public <R> R getInstanceOrElse(java.lang.reflect.Type type, R defaultValue) {
            Object value = find(type);
            return value == null ? defaultValue : (R) value;
        }

        @Override
        @SuppressWarnings("unchecked")
        public <R> R getInstanceOrElse(java.lang.reflect.Type type, kotlin.jvm.functions.Function0<? extends R> defaultValue) {
            Object value = find(type);
            return value == null ? defaultValue.invoke() : (R) value;
        }

        @Override
        @SuppressWarnings("unchecked")
        public <R> R getInstanceOrNull(java.lang.reflect.Type type) {
            return (R) find(type);
        }

        @Override
        public <R, K> R getKeyedInstance(java.lang.reflect.Type type, K key) {
            throw new NoSuchElementException(type.getTypeName() + "#" + key);
        }

        @Override
        public <R, K> R getKeyedInstanceOrElse(java.lang.reflect.Type type, K key, R defaultValue) {
            return defaultValue;
        }

        @Override
        public <R, K> R getKeyedInstanceOrElse(java.lang.reflect.Type type, K key, kotlin.jvm.functions.Function0<? extends R> defaultValue) {
            return defaultValue.invoke();
        }

        @Override
        public <R, K> R getKeyedInstanceOrNull(java.lang.reflect.Type type, K key) {
            return null;
        }
    }
    private static String safeText(java.util.function.Supplier<String> reader) {
        try {
            String value = reader.get();
            return value == null ? "" : value;
        } catch (RuntimeException notInitialized) {
            return "";
        }
    }

    private static void keepUrl(SManga manga, String requestUrl) {
        if (manga == null) return;
        boolean unset;
        try {
            String current = manga.getUrl();
            unset = current == null || current.isEmpty();
        } catch (RuntimeException notInitialized) {
            unset = true;
        }
        if (unset) manga.setUrl(requestUrl);
    }
}
