package app.youshiki;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLClassLoader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Enumeration;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/** Gate 0: proves the JVM can load new code from a writable container. */
public final class RuntimeProbe {
    private static final StringBuilder LOG = new StringBuilder();

    private static void record(String name, boolean ok, String detail, long nanos) {
        LOG.append(ok ? "PASS " : "FAIL ")
           .append(name)
           .append(" (").append(nanos / 1_000_000).append(" ms)\n");
        if (detail != null && !detail.isEmpty()) {
            LOG.append("  ").append(detail.replace("\n", "\n  ")).append('\n');
        }
    }

    @FunctionalInterface
    private interface Step {
        String run() throws Exception;
    }

    private static void step(String name, Step step) {
        long start = System.nanoTime();
        try {
            record(name, true, step.run(), System.nanoTime() - start);
        } catch (Throwable error) {
            record(name, false, describe(error), System.nanoTime() - start);
        }
    }

    public static synchronized String run(String writableDirectory, String payloadJarPath) {
        LOG.setLength(0);
        LOG.append("JVM: ").append(System.getProperty("java.vm.name"))
           .append(" / ").append(System.getProperty("java.vm.version")).append('\n');
        LOG.append("Runtime version: ").append(System.getProperty("java.runtime.version")).append('\n');
        LOG.append("java.home: ").append(System.getProperty("java.home")).append('\n');
        LOG.append("writable: ").append(writableDirectory).append('\n');
        LOG.append("payload source: ").append(payloadJarPath).append("\n\n");

        File writable = new File(writableDirectory);
        if (!writable.isDirectory() && !writable.mkdirs()) {
            return LOG.append("FAIL writable directory unavailable\n").toString();
        }

        Path copiedJar = null;
        long copyStart = System.nanoTime();
        try {
            Path source = Path.of(payloadJarPath);
            copiedJar = writable.toPath().resolve("ProbePayload-copy.jar");
            Files.copy(source, copiedJar, StandardCopyOption.REPLACE_EXISTING);
            record("copy external jar into writable container", true,
                    copiedJar + " (" + Files.size(copiedJar) + " bytes)", System.nanoTime() - copyStart);
        } catch (Throwable t) {
            record("copy external jar into writable container", false, describe(t), System.nanoTime() - copyStart);
        }

        long zipStart = System.nanoTime();
        try {
            if (copiedJar == null) throw new IllegalStateException("jar not copied");
            int entries = 0;
            boolean payloadFound = false;
            try (ZipFile zip = new ZipFile(copiedJar.toFile())) {
                Enumeration<? extends ZipEntry> enumeration = zip.entries();
                while (enumeration.hasMoreElements()) {
                    ZipEntry entry = enumeration.nextElement();
                    entries++;
                    if (entry.getName().equals("app/youshiki/Payload.class")) payloadFound = true;
                }
            }
            record("zip read", payloadFound, entries + " entries, Payload.class present=" + payloadFound,
                    System.nanoTime() - zipStart);
        } catch (Throwable t) {
            record("zip read", false, describe(t), System.nanoTime() - zipStart);
        }

        long loadStart = System.nanoTime();
        ClassLoader loader = null;
        Class<?> payloadClass = null;
        try {
            if (copiedJar == null) throw new IllegalStateException("jar not copied");
            try {
                Class.forName("app.youshiki.Payload", false, ClassLoader.getSystemClassLoader());
                throw new IllegalStateException("Payload unexpectedly on system classpath");
            } catch (ClassNotFoundException expected) {
                // Only the writable-container loader may resolve this class.
            }
            loader = new URLClassLoader(new URL[]{copiedJar.toUri().toURL()}, ClassLoader.getPlatformClassLoader());
            payloadClass = Class.forName("app.youshiki.Payload", true, loader);
            Object value = payloadClass.getMethod("value").invoke(null);
            boolean isolated = payloadClass.getClassLoader() == loader;
            record("dynamic class load + reflection", isolated && "youshiki-payload-ok".equals(value),
                    "value=" + value + ", isolated=" + isolated
                    + ", origin=" + payloadClass.getProtectionDomain().getCodeSource().getLocation(),
                    System.nanoTime() - loadStart);
        } catch (Throwable t) {
            record("dynamic class load + reflection", false, describe(t), System.nanoTime() - loadStart);
        }

        long unicodeStart = System.nanoTime();
        try {
            String original = "\u65e5\u672c\u8a9e \u2014 manga \u2713 \uD83D\uDCD6";
            byte[] utf8 = original.getBytes(StandardCharsets.UTF_8);
            String roundTrip = new String(utf8, StandardCharsets.UTF_8);
            record("unicode roundtrip", original.equals(roundTrip), roundTrip, System.nanoTime() - unicodeStart);
        } catch (Throwable t) {
            record("unicode roundtrip", false, describe(t), System.nanoTime() - unicodeStart);
        }

        long threadStart = System.nanoTime();
        try {
            final String[] threadValue = new String[1];
            Thread worker = new Thread(() -> threadValue[0] = "thread-ok", "youshiki-probe-worker");
            worker.start();
            worker.join(5000);
            record("worker thread join", "thread-ok".equals(threadValue[0]) && !worker.isAlive(),
                    "value=" + threadValue[0], System.nanoTime() - threadStart);
        } catch (Throwable t) {
            record("worker thread join", false, describe(t), System.nanoTime() - threadStart);
        }

        long httpsStart = System.nanoTime();
        try {
            URL url = new URL("https://example.com/");
            HttpURLConnection connection = (HttpURLConnection) url.openConnection();
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(15000);
            connection.setRequestMethod("GET");
            connection.setRequestProperty("User-Agent", "Youshiki-RuntimeProbe/1");
            int status = connection.getResponseCode();
            String body;
            try (InputStream stream = status >= 400 ? connection.getErrorStream() : connection.getInputStream()) {
                body = stream == null ? "" : readSome(stream, 256);
            }
            boolean ok = status >= 200 && status < 400 && body.toLowerCase().contains("<html");
            record("HTTPS GET example.com", ok, "status=" + status + ", bytes=" + body.length(),
                    System.nanoTime() - httpsStart);
            connection.disconnect();
        } catch (Throwable t) {
            record("HTTPS GET example.com", false, describe(t), System.nanoTime() - httpsStart);
        }

        if (loader != null) {
            try { ((URLClassLoader) loader).close(); } catch (Exception ignored) { }
        }

        LOG.append("\nModule checks (needed by extension dependencies):\n");
        step("java.logging logger", () -> {
            java.util.logging.Logger logger = java.util.logging.Logger.getLogger("app.youshiki.probe");
            logger.log(java.util.logging.Level.INFO, "probe");
            return "handlers=" + logger.getParent().getHandlers().length;
        });
        step("java.xml parse", () -> {
            javax.xml.parsers.DocumentBuilderFactory factory = javax.xml.parsers.DocumentBuilderFactory.newInstance();
            org.w3c.dom.Document document = factory.newDocumentBuilder()
                    .parse(new org.xml.sax.InputSource(new java.io.StringReader("<probe><ok>yes</ok></probe>")));
            String value = document.getDocumentElement().getTextContent();
            if (!"yes".equals(value)) throw new IllegalStateException("text=" + value);
            return "parser=" + factory.getClass().getSimpleName() + ", text=" + value;
        });
        step("jdk.unsupported Unsafe", () -> {
            java.lang.reflect.Field field = Class.forName("sun.misc.Unsafe").getDeclaredField("theUnsafe");
            field.setAccessible(true);
            return "instance=" + (field.get(null) != null);
        });
        step("jdk.zipfs jar filesystem", () -> {
            Path jar = Files.createTempFile("youshiki-probe", ".jar");
            Files.delete(jar);
            try (java.nio.file.FileSystem fileSystem =
                         java.nio.file.FileSystems.newFileSystem(java.net.URI.create("jar:" + jar.toUri()),
                                 java.util.Map.of("create", "true"))) {
                Path entry = fileSystem.getPath("/probe.txt");
                Files.writeString(entry, "zip ok");
                if (!"zip ok".equals(Files.readString(entry))) throw new IllegalStateException("readback failed");
            }
            Files.deleteIfExists(jar);
            return "jar filesystem created and removed";
        });

        LOG.append("\nInformational:\n");
        for (String name : new String[] {
                "java.util.logging.Logger", "javax.xml.parsers.DocumentBuilderFactory",
                "java.util.prefs.Preferences", "java.awt.image.BufferedImage",
                "sun.security.ec.SunEC" }) {
            try {
                Class<?> type = Class.forName(name, false, ClassLoader.getPlatformClassLoader());
                LOG.append("AVAILABLE ").append(name).append(" in ").append(type.getModule().getName()).append('\n');
            } catch (ClassNotFoundException | LinkageError error) {
                LOG.append("UNAVAILABLE ").append(name).append(": ").append(describe(error)).append('\n');
            }
        }

        int passes = 0;
        int fails = 0;
        for (String line : LOG.toString().split("\n")) {
            if (line.startsWith("PASS ")) passes++;
            if (line.startsWith("FAIL ")) fails++;
        }
        LOG.append('\n').append("RESULT: ").append(passes).append(" passed, ").append(fails).append(" failed\n");
        return LOG.toString();
    }

    private static String describe(Throwable t) {
        Throwable cause = t;
        List<String> parts = new ArrayList<>();
        while (cause != null) {
            parts.add(cause.getClass().getName() + ": " + cause.getMessage());
            cause = cause.getCause() == cause ? null : cause.getCause();
        }
        return String.join("\n  caused by ", parts);
    }

    private static String readSome(InputStream stream, int limit) throws Exception {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[512];
        int total = 0;
        int read;
        while (total < limit && (read = stream.read(buffer, 0, Math.min(buffer.length, limit - total))) != -1) {
            output.write(buffer, 0, read);
            total += read;
        }
        return output.toString(StandardCharsets.UTF_8);
    }

    public static void main(String[] args) throws Exception {
        String directory = args.length > 0 ? args[0] : Files.createTempDirectory("youshiki-probe").toString();
        String jar = args.length > 1 ? args[1] : "ProbePayload.jar";
        System.out.println(run(directory, jar));
    }
}
