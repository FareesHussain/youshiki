package app.youshiki;

import android.app.Application;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.SharedPreferences;
import android.content.pm.ApplicationInfo;
import com.android.apksig.ApkVerifier;
import com.googlecode.d2j.dex.Dex2jar;
import com.googlecode.d2j.reader.MultiDexFileReader;
import com.googlecode.dex2jar.tools.BaksmaliBaseDexExceptionHandler;
import eu.kanade.tachiyomi.network.NetworkHelper;
import eu.kanade.tachiyomi.source.Source;
import eu.kanade.tachiyomi.source.SourceFactory;
import kotlin.Unit;
import kotlinx.serialization.json.Json;
import kotlinx.serialization.json.JsonArray;
import kotlinx.serialization.json.JsonElement;
import kotlinx.serialization.json.JsonKt;
import kotlinx.serialization.json.JsonObject;
import kotlinx.serialization.json.JsonPrimitive;
import kotlinx.serialization.protobuf.ProtoBuf;
import net.dongliu.apk.parser.ApkFile;
import net.dongliu.apk.parser.bean.ApkMeta;
import net.dongliu.apk.parser.bean.UseFeature;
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
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.NoSuchElementException;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/** Shared APK inspection, conversion, and runtime wiring for the engine facade. */
public final class EngineSupport {
    private static final Json JSON = Json.Default;

    private EngineSupport() {}

    /** One certificate keeps its existing fingerprint. Multiple certificates bind as one complete set. */
    static String signerIdentity(java.util.Collection<String> fingerprints) throws Exception {
        Set<String> signers = new java.util.TreeSet<>();
        for (String fingerprint : fingerprints) {
            if (fingerprint == null || !fingerprint.matches("[0-9a-fA-F]{64}")) {
                throw new SecurityException("APK has an invalid signer fingerprint");
            }
            signers.add(fingerprint.toLowerCase(java.util.Locale.ROOT));
        }
        if (signers.isEmpty()) throw new SecurityException("APK has no signer certificate");
        return signers.size() == 1 ? signers.iterator().next()
                : sha256Hex(("signer-set-v1\n" + String.join("\n", signers)).getBytes(StandardCharsets.UTF_8));
    }

    public static final class Inspect {
        public final Path apk;
        public final byte[] bytes;
        public final String sha256;
        public final String packageName;
        public final String name;
        public final String versionName;
        public final long versionCode;
        public final int minSdk;
        public final int targetSdk;
        public final String factory;
        public final String libVersion;
        public final String signerSha256;
        public final String contentWarning;
        public final String manifestExtensionLib;

        Inspect(Path apk, byte[] bytes, String sha256, ApkMeta meta, String factory,
                String libVersion, String signerSha256, String contentWarning,
                String manifestExtensionLib) {
            this.apk = apk;
            this.bytes = bytes;
            this.sha256 = sha256;
            this.packageName = meta.getPackageName();
            this.name = labelOf(meta);
            this.versionName = meta.getVersionName();
            this.versionCode = meta.getVersionCode() == null ? 0 : meta.getVersionCode();
            this.minSdk = parseInt(meta.getMinSdkVersion(), 21);
            this.targetSdk = parseInt(meta.getTargetSdkVersion(), minSdk);
            this.factory = factory;
            this.libVersion = libVersion;
            this.signerSha256 = signerSha256;
            this.contentWarning = contentWarning;
            this.manifestExtensionLib = manifestExtensionLib;
        }
    }

    public static final class ConvertResult {
        public final int dexClasses;
        public final String repair;
        public final int jarBytes;

        ConvertResult(int dexClasses, String repair, int jarBytes) {
            this.dexClasses = dexClasses;
            this.repair = repair;
            this.jarBytes = jarBytes;
        }
    }

    /** Inspect the APK and require the expected signer. Install uses this. */
    public static Inspect inspect(Path apk, String expectedSigner) throws Exception {
        if (expectedSigner == null || expectedSigner.isBlank()) {
            throw new SecurityException("expectedSigner is required");
        }
        return parse(apk, expectedSigner);
    }

    /** Inspect the APK and verify its signature without a trust decision. Loads no code. */
    public static Inspect describe(Path apk) throws Exception {
        return parse(apk, null);
    }

    private static Inspect parse(Path apk, String expectedSigner) throws Exception {
        byte[] bytes = Files.readAllBytes(apk);
        String sha = sha256Hex(bytes);
        ApkMeta meta;
        String manifestXml;
        try (ApkFile apkFile = new ApkFile(apk.toFile())) {
            manifestXml = apkFile.getManifestXml();
            meta = apkFile.getApkMeta();
        }
        AndroidManifestParser.AndroidManifest manifest =
                (AndroidManifestParser.AndroidManifest) AndroidManifestParser.INSTANCE.parse(
                        new ByteArrayInputStream(manifestXml.getBytes(StandardCharsets.UTF_8)));
        String factory = null;
        String manifestLib = null;
        String contentWarning = null;
        boolean nsfw = false;
        if (manifest.getApplication() != null && manifest.getApplication().getMetaData() != null) {
            for (AndroidManifestParser.MetaData data : manifest.getApplication().getMetaData()) {
                String name = data.getName();
                if ("tachiyomi.extension.class".equals(name)
                        || "tachiyomi.extension.factory".equals(name)) {
                    factory = data.getValue();
                } else if ("tachiyomix.extensionLib".equals(name)) {
                    manifestLib = data.getValue();
                } else if ("tachiyomix.contentWarning".equals(name)) {
                    contentWarning = data.getValue();
                } else if ("tachiyomi.extension.nsfw".equals(name)
                        && data.getValue() != null && "1".equals(data.getValue().trim())) {
                    nsfw = true;
                }
            }
        }
        contentWarning = contentWarning == null
                ? (nsfw ? "NSFW" : "SAFE")
                : switch (contentWarning.trim()) {
                    case "1" -> "MIXED";
                    case "2" -> "NSFW";
                    default -> "SAFE";
                };
        if (factory == null || factory.isBlank()) {
            throw new IllegalStateException("APK has no tachiyomi.extension.class metadata");
        }
        boolean extensionFeature = false;
        if (meta.getUsesFeatures() != null) {
            for (UseFeature feature : meta.getUsesFeatures()) {
                if ("tachiyomi.extension".equals(feature.getName())) {
                    extensionFeature = true;
                }
            }
        }
        if (!extensionFeature) {
            throw new IllegalStateException("APK has no tachiyomi.extension uses-feature");
        }

        int minSdk = parseInt(meta.getMinSdkVersion(), 21);
        ApkVerifier.Result result = new ApkVerifier.Builder(apk.toFile())
                .setMinCheckedPlatformVersion(Math.max(minSdk, 24))
                .build()
                .verify();
        if (!result.isVerified()) {
            throw new SecurityException("APK signature is not valid: " + result.getAllErrors());
        }
        List<String> signers = new ArrayList<>();
        for (java.security.cert.X509Certificate certificate : result.getSignerCertificates()) {
            signers.add(sha256Hex(certificate.getEncoded()));
        }
        if (signers.isEmpty()) {
            throw new SecurityException("APK has no signer certificate");
        }
        String signer = signerIdentity(signers);
        if (expectedSigner != null && !signer.equalsIgnoreCase(expectedSigner)) {
            throw new SecurityException("APK signer mismatch: expected " + expectedSigner
                    + " got signer-set identity " + signer);
        }

        String libVersion = inferLibVersion(manifestLib, meta.getVersionName());
        if (!"1.4".equals(libVersion) && !"1.6".equals(libVersion)) {
            throw new IllegalStateException("unsupported extension lib " + libVersion
                    + " (manifest=" + manifestLib + ", version=" + meta.getVersionName() + ")");
        }
        return new Inspect(apk, bytes, sha, meta, factory, libVersion, signer,
                contentWarning, manifestLib);
    }

    public static ConvertResult convert(Inspect inspect, Path destinationJar) throws Exception {
        Path parent = destinationJar.toAbsolutePath().getParent();
        Files.createDirectories(parent);
        Path temp = Files.createTempDirectory(parent, ".convert-");
        try {
            Path dexJar = temp.resolve("dex2jar.jar");
            Path mergedJar = temp.resolve("merged.jar");
            com.googlecode.d2j.reader.BaseDexFileReader reader = MultiDexFileReader.open(inspect.bytes);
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
                throw new IllegalStateException("dex2jar reported translation errors");
            }
            List<byte[]> dexFiles = readDexFiles(inspect.apk);
            mergeApkResources(inspect.apk, dexJar, mergedJar);
            DexRepair.Stats repair = DexRepair.apply(mergedJar, dexFiles, destinationJar);
            return new ConvertResult(reader.getClassNames().size(), repair.toString(),
                    (int) Files.size(destinationJar));
        } finally {
            deleteTree(temp);
        }
    }

    public static final class Loaded implements AutoCloseable {
        public final URLClassLoader loader;
        public final List<Source> sources;

        Loaded(URLClassLoader loader, List<Source> sources) {
            this.loader = loader;
            this.sources = sources;
        }

        @Override
        public void close() throws IOException {
            loader.close();
        }
    }

    public static final class ExtensionLoadException extends Exception {
        public final String target;
        public final String phase;
        public final ClassLoader loader;

        ExtensionLoadException(String phase, String target, ClassLoader loader, Throwable cause) {
            super("extension " + phase + " failed for " + target
                    + (cause == null ? "" : ": " + describeChain(cause))
                    + " (loader=" + describeLoader(loader)
                    + ", parent=" + describeLoader(loader == null ? null : loader.getParent()) + ")",
                    cause);
            this.phase = phase;
            this.target = target;
            this.loader = loader;
        }

        /** The full cause chain, because a wrapper such as InvocationTargetException hides the real error. */
        static String describeChain(Throwable error) {
            StringBuilder text = new StringBuilder();
            for (Throwable item = error; item != null && item != item.getCause(); item = item.getCause()) {
                if (text.length() > 0) text.append(" <- ");
                text.append(item.getClass().getName());
                if (item.getMessage() != null) text.append(": ").append(item.getMessage());
            }
            return text.toString();
        }
    }

    /**
     * The engine jar owns the Tachiyomi API classes. The extension jar is the only URL
     * in this loader, and URLClassLoader delegates to its parent first, so API classes
     * must always resolve from the engine loader rather than from the extension jar.
     */
    public static URLClassLoader newLoader(Path jar) throws IOException {
        ClassLoader parent = engineClassLoader();
        return new URLClassLoader(new URL[]{jar.toUri().toURL()}, parent);
    }

    public static ClassLoader engineClassLoader() {
        ClassLoader loader = Engine.class.getClassLoader();
        if (loader == null) loader = EngineSupport.class.getClassLoader();
        if (loader == null) loader = Thread.currentThread().getContextClassLoader();
        if (loader == null) loader = ClassLoader.getSystemClassLoader();
        return loader;
    }

    public static String describeLoader(ClassLoader loader) {
        if (loader == null) return "null";
        return loader.getClass().getName() + "@" + Integer.toHexString(System.identityHashCode(loader));
    }

    public static List<String> classNames(Path jar) throws IOException {
        List<String> names = new ArrayList<>();
        try (ZipFile zip = new ZipFile(jar.toFile())) {
            for (ZipEntry entry : Collections.list(zip.entries())) {
                String name = entry.getName();
                if (entry.isDirectory() || !name.endsWith(".class")) continue;
                if (name.startsWith("META-INF/versions/")) continue;
                String className = name.substring(0, name.length() - 6).replace('/', '.');
                if (className.equals("module-info") || className.endsWith(".module-info")) continue;
                names.add(className);
            }
        }
        Collections.sort(names);
        return names;
    }

    /// The factory class a manifest names. A 1.4 APK writes `.KavitaFactory`, which means the
    /// class sits in the APK package. A path-shaped value becomes a dotted name. Anything else is
    /// already a class name.
    static String factoryName(String factory, String apkPackage) {
        String name = factory == null ? "" : factory.trim();
        if (name.startsWith(".")) {
            name = (apkPackage == null ? "" : apkPackage.trim()) + name;
        }
        return name.replace('/', '.');
    }

    public static Loaded load(Path jar, String factory, String apkPackage) throws Exception {
        URLClassLoader loader = newLoader(jar);
        String identity = factoryName(factory, apkPackage);
        try {
            Class<?> factoryClass;
            try {
                factoryClass = Class.forName(identity, true, loader);
            } catch (Throwable error) {
                throw new ExtensionLoadException("factory-load", identity, loader, error);
            }
            Object instance;
            try {
                instance = factoryClass.getDeclaredConstructor().newInstance();
            } catch (Throwable error) {
                throw new ExtensionLoadException("factory-init", identity, loader, error);
            }
            List<Source> sources;
            try {
                if (instance instanceof SourceFactory) {
                    sources = ((SourceFactory) instance).createSources();
                } else if (instance instanceof Source) {
                    sources = List.of((Source) instance);
                } else {
                    throw new IllegalStateException(identity + " is neither Source nor SourceFactory");
                }
            } catch (Throwable error) {
                throw new ExtensionLoadException("createSources", identity, loader, error);
            }
            return new Loaded(loader, sources);
        } catch (Throwable error) {
            try {
                loader.close();
            } catch (IOException closeError) {
                error.addSuppressed(closeError);
            }
            throw error;
        }
    }

    public static final class Prepared {
        public final Application application;
        public final NetworkHelper network;
        private final HarnessContext context;

        Prepared(Application application, NetworkHelper network, HarnessContext context) {
            this.application = application;
            this.network = network;
            this.context = context;
        }

        /** Removes one named store from the cache and deletes its durable file. */
        public boolean clearPreferences(String name) {
            return context.clearPreferences(name);
        }

        /** Work-relative path of one named preference file, for explicit reporting. */
        public String preferencesPath(String name) {
            return "shared_prefs/" + context.preferencesFile(name).getFileName();
        }
    }

    public static Prepared prepareRuntime(File root) {
        HarnessContext context = new HarnessContext(root);
        Application application = new Application();
        application.attach(context);
        application.onCreate();
        NetworkHelper network = EngineNetwork.networkHelper(context, root);
        InjektKt.setInjekt(new InjektScope(new Registrar(application, network)));
        return new Prepared(application, network, context);
    }

    public static String sha256Hex(byte[] bytes) throws Exception {
        return java.util.HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }

    /** A bad or missing label must not fail inspection or install. */
    private static String labelOf(ApkMeta meta) {
        try {
            String label = meta.getLabel();
            return label == null || label.isBlank() ? meta.getPackageName() : label;
        } catch (Throwable error) {
            return meta.getPackageName();
        }
    }

    private static String inferLibVersion(String manifestLib, String versionName) {
        if (manifestLib != null) {
            Matcher matcher = Pattern.compile("(1\\.[46])").matcher(manifestLib);
            if (matcher.find()) {
                return matcher.group(1);
            }
        }
        if (versionName != null) {
            Matcher matcher = Pattern.compile("^(1\\.[46])(?:\\.|$)").matcher(versionName);
            if (matcher.find()) {
                return matcher.group(1);
            }
        }
        return "unknown";
    }

    private static int parseInt(String value, int fallback) {
        if (value == null) {
            return fallback;
        }
        try {
            return Integer.parseInt(value);
        } catch (NumberFormatException error) {
            return fallback;
        }
    }

    private static List<byte[]> readDexFiles(Path apk) throws IOException {
        List<byte[]> result = new ArrayList<>();
        try (ZipFile zip = new ZipFile(apk.toFile())) {
            List<ZipEntry> entries = new ArrayList<>();
            for (ZipEntry entry : Collections.list(zip.entries())) {
                if (dexIndex(entry.getName()) >= 0) {
                    entries.add(entry);
                }
            }
            entries.sort(Comparator.comparingInt(entry -> dexIndex(entry.getName())));
            for (ZipEntry entry : entries) {
                try (InputStream in = zip.getInputStream(entry)) {
                    result.add(in.readAllBytes());
                }
            }
        }
        return result;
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
                if (skipEntry(name) || seen.contains(name)) {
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

    private static boolean skipEntry(String name) {
        if (name.equals("AndroidManifest.xml") || name.equals("resources.arsc")
                || dexIndex(name) >= 0 || name.equals("META-INF/MANIFEST.MF")) {
            return true;
        }
        return name.endsWith(".RSA") || name.endsWith(".DSA") || name.endsWith(".SF");
    }

    private static int dexIndex(String name) {
        if (name.equals("classes.dex")) {
            return 1;
        }
        Matcher matcher = Pattern.compile("classes(\\d+)\\.dex").matcher(name);
        return matcher.matches() ? Integer.parseInt(matcher.group(1)) : -1;
    }

    /** Deletes a tree. Returns false when any entry survives, so removal can report it. */
    public static boolean deleteTree(Path root) {
        if (root == null || !Files.exists(root)) {
            return true;
        }
        boolean[] removed = {true};
        try (var stream = Files.walk(root)) {
            stream.sorted(Comparator.reverseOrder()).forEach(path -> {
                try {
                    Files.deleteIfExists(path);
                } catch (IOException ignored) {
                    removed[0] = false;
                }
            });
        } catch (IOException ignored) {
            removed[0] = false;
        }
        return removed[0];
    }

    /**
     * SharedPreferences backed by one JSON file per store name. Extension settings use this
     * through {@code ConfigurableSource.getSourcePreferences()}, so a value the user saves
     * must still be there after a relaunch. Values keep their Java type.
     */
    private static final class StoredPreferences implements SharedPreferences {
        private final Map<String, Object> values = new HashMap<>();
        private final Path file;

        StoredPreferences(Path file) {
            this.file = file;
            loadFile();
        }

        private void loadFile() {
            if (file == null || !Files.isRegularFile(file)) {
                return;
            }
            try {
                JsonElement root = JSON.parseToJsonElement(Files.readString(file, StandardCharsets.UTF_8));
                if (!(root instanceof JsonObject object)) {
                    return;
                }
                if (!(object.get("values") instanceof JsonObject entries)) {
                    return;
                }
                for (Map.Entry<String, JsonElement> entry : entries.entrySet()) {
                    if (!(entry.getValue() instanceof JsonObject item)) {
                        continue;
                    }
                    Object decoded = decodeValue(field(item, "t"), item.get("v"));
                    if (decoded != null) {
                        values.put(entry.getKey(), decoded);
                    }
                }
            } catch (Throwable ignored) {
                // A corrupt store must not stop the engine. Start from empty, as Android does.
            }
        }

        private void saveFile() {
            if (file == null) {
                return;
            }
            Map<String, Object> encoded = new LinkedHashMap<>();
            for (Map.Entry<String, Object> entry : values.entrySet()) {
                Map<String, Object> item = new LinkedHashMap<>();
                Object value = entry.getValue();
                if (value instanceof String text) {
                    item.put("t", "string");
                    item.put("v", text);
                } else if (value instanceof Integer number) {
                    item.put("t", "int");
                    item.put("v", number);
                } else if (value instanceof Long number) {
                    item.put("t", "long");
                    item.put("v", number);
                } else if (value instanceof Float number) {
                    item.put("t", "float");
                    item.put("v", number);
                } else if (value instanceof Boolean flag) {
                    item.put("t", "boolean");
                    item.put("v", flag);
                } else if (value instanceof Set<?> set) {
                    List<Object> list = new ArrayList<>();
                    for (Object element : set) {
                        if (element instanceof String text) {
                            list.add(text);
                        }
                    }
                    item.put("t", "stringSet");
                    item.put("v", list);
                } else {
                    continue;
                }
                encoded.put(entry.getKey(), item);
            }
            Map<String, Object> root = new LinkedHashMap<>();
            root.put("version", 1);
            root.put("values", encoded);
            try {
                Files.createDirectories(file.getParent());
                Path temp = file.resolveSibling(file.getFileName() + ".tmp");
                Files.writeString(temp, Engine.toJson(root), StandardCharsets.UTF_8);
                try {
                    Files.move(temp, file, StandardCopyOption.REPLACE_EXISTING,
                            StandardCopyOption.ATOMIC_MOVE);
                } catch (Exception error) {
                    Files.move(temp, file, StandardCopyOption.REPLACE_EXISTING);
                }
            } catch (Exception ignored) {
                // Saving is best effort. The in-memory value stays correct for this session.
            }
        }

        private static String field(JsonObject object, String key) {
            JsonElement element = object.get(key);
            return element instanceof JsonPrimitive primitive ? primitive.getContent() : "";
        }

        private static Object decodeValue(String type, JsonElement value) {
            try {
                return switch (type) {
                    case "string" -> value instanceof JsonPrimitive text && text.isString()
                            ? text.getContent() : null;
                    case "int" -> Integer.parseInt(field(value));
                    case "long" -> Long.parseLong(field(value));
                    case "float" -> Float.parseFloat(field(value));
                    case "boolean" -> Boolean.parseBoolean(field(value));
                    case "stringSet" -> {
                        if (!(value instanceof JsonArray array)) {
                            yield null;
                        }
                        Set<String> set = new LinkedHashSet<>();
                        for (JsonElement element : array) {
                            if (element instanceof JsonPrimitive text) {
                                set.add(text.getContent());
                            }
                        }
                        yield set;
                    }
                    default -> null;
                };
            } catch (RuntimeException error) {
                return null;
            }
        }

        private static String field(JsonElement value) {
            if (!(value instanceof JsonPrimitive primitive)) {
                throw new IllegalArgumentException("not a primitive");
            }
            return primitive.getContent();
        }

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
                    saveFile();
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
            String store = name == null || name.isBlank() ? "default" : name;
            synchronized (preferences) {
                return preferences.computeIfAbsent(store, key -> new StoredPreferences(preferencesFile(key)));
            }
        }

        Path preferencesFile(String name) {
            String store = name == null || name.isBlank() ? "default" : name;
            String file = URLEncoder.encode(store, StandardCharsets.UTF_8) + ".json";
            return new File(new File(root, "shared_prefs"), file).toPath();
        }

        boolean clearPreferences(String name) {
            String store = name == null || name.isBlank() ? "default" : name;
            synchronized (preferences) {
                preferences.remove(store);
            }
            try {
                return Files.deleteIfExists(preferencesFile(store));
            } catch (IOException error) {
                return false;
            }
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
            return "app.farees.youshiki";
        }

        @Override
        public ApplicationInfo getApplicationInfo() {
            ApplicationInfo info = new ApplicationInfo();
            info.packageName = "app.farees.youshiki";
            info.flags = ApplicationInfo.FLAG_DEBUGGABLE;
            return info;
        }

        @Override
        public ClassLoader getClassLoader() {
            return engineClassLoader();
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

    private static final class Registrar implements InjektRegistrar {
        private final Application application;
        private final NetworkHelper network;
        private static final Json JSON = JsonKt.Json(Json.Default, builder -> {
            builder.setIgnoreUnknownKeys(true);
            builder.setExplicitNulls(false);
            return Unit.INSTANCE;
        });

        Registrar(Application application, NetworkHelper network) {
            this.application = application;
            this.network = network;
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
                return network;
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
}
