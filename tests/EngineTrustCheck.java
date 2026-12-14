package app.youshiki;

import kotlinx.serialization.json.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

/**
 * Run after the engine build. Uses an isolated temp folder and the unchanged signed fixture.
 * /opt/homebrew/opt/openjdk/bin/javac -cp Java/YoushikiEngine.jar -d /tmp/trust-check tests/EngineTrustCheck.java
 * /opt/homebrew/opt/openjdk/bin/java -cp /tmp/trust-check:Java/YoushikiEngine.jar app.youshiki.EngineTrustCheck engine/compat/fixtures/tachiyomi-all.webtoons-v1.6.2.apk
 */
public final class EngineTrustCheck {
    private static final Json JSON = Json.Default;
    private static int checks;
    private static final String A = "a".repeat(64);
    private static final String B = "b".repeat(64);

    public static void main(String[] args) throws Exception {
        Path work = Files.createTempDirectory("youshiki-trust-");
        try {
            check(EngineSupport.signerIdentity(List.of(A)).equals(A), "one signer keeps the certificate fingerprint");
            String both = EngineSupport.signerIdentity(List.of(A, B));
            check(!both.equals(A) && !both.equals(B), "the identity covers every signer");
            check(both.equals(EngineSupport.signerIdentity(List.of(B, A))), "signer order does not change identity");
            check(both.equals(EngineSupport.signerIdentity(List.of(A.toUpperCase(Locale.ROOT), B, A))), "signer identity is a normalized set");
            denied(() -> EngineSupport.signerIdentity(List.of()), "empty signer set");
            denied(() -> Engine.requireTrusted(work, "test.source", A), "missing approval");
            trust(work, "test.source", A);
            Engine.requireTrusted(work, "test.source", A);
            denied(() -> Engine.requireTrusted(work, "other.source", A), "approval belongs to one package");
            denied(() -> Engine.requireTrusted(work, "test.source", B), "approval belongs to one signer set");
            Files.writeString(work.resolve("extension-trust.json"), "{\"schemaVersion\":1,\"payload\":[]}");
            denied(() -> Engine.requireTrusted(work, "test.source", A), "revoked approval");
            Files.writeString(work.resolve("extension-trust.json"), "{\"schemaVersion\":2,\"payload\":[]}");
            denied(() -> Engine.requireTrusted(work, "test.source", A), "newer trust schema");
            Files.writeString(work.resolve("extension-trust.json"), "broken");
            denied(() -> Engine.requireTrusted(work, "test.source", A), "damaged approval file");

            policy(work, "[\"SAFE\"]", true);
            Engine.requireContentAllowed(work, "SAFE");
            denied(() -> Engine.requireContentAllowed(work, "NSFW"), "installed NSFW source is blocked");
            denied(() -> Engine.requireContentAllowed(work, "MIXED"), "installed mixed source is blocked");
            denied(() -> Engine.requireContentAllowed(work, "UNKNOWN"), "unknown warning is not guessed safe");
            policy(work, "[]", false);
            Engine.requireContentAllowed(work, "NSFW");
            policy(work, "[\"SAFE\",\"MIXED\",\"NSFW\"]", true);
            Engine.requireContentAllowed(work, "NSFW");
            policy(work, "[\"invalid\"]", true);
            denied(() -> Engine.requireContentAllowed(work, "SAFE"), "damaged content policy fails closed");
            Files.delete(work.resolve("source-policy.json"));

            check(args.length == 1, "pass the signed APK fixture path");
            Path apk = Paths.get(args[0]);
            EngineSupport.Inspect inspected = EngineSupport.describe(apk);
            trust(work, inspected.packageName, inspected.signerSha256);
            JsonObject installed = object(Engine.install(apk.toString(), work.toString(), inspected.signerSha256));
            check(ok(installed), "real signed fixture installs");
            Path index = work.resolve("Extensions/index.json");
            Path jar = work.resolve(text(installed, "jar"));
            Path storedAPK = work.resolve(text(installed, "apk"));
            byte[] indexBefore = Files.readAllBytes(index);
            String jarBefore = EngineSupport.sha256Hex(Files.readAllBytes(jar));
            String apkBefore = EngineSupport.sha256Hex(Files.readAllBytes(storedAPK));
            JsonObject listing = object(Engine.listSources(work.toString()));
            JsonArray sources = (JsonArray) listing.get("sources");
            check(!sources.isEmpty(), "signed fixture exposes its real source");
            String source = text((JsonObject) sources.get(0), "sourceId");

            // Fail publication after conversion and metadata collection. The old install must survive.
            Path blockedPublication = Files.createDirectory(work.resolve("Extensions/index.json.tmp"));
            JsonObject failed = object(Engine.install(apk.toString(), work.toString(), inspected.signerSha256));
            check(!ok(failed), "failed index publication reports failure");
            check(Arrays.equals(indexBefore, Files.readAllBytes(index)), "failed replacement preserves the old index");
            check(jarBefore.equals(EngineSupport.sha256Hex(Files.readAllBytes(jar))), "failed replacement preserves working code");
            check(apkBefore.equals(EngineSupport.sha256Hex(Files.readAllBytes(storedAPK))), "failed replacement preserves the original APK");
            Files.delete(blockedPublication);

            Files.writeString(work.resolve("extension-trust.json"), "{\"schemaVersion\":1,\"payload\":[]}");
            check(!ok(object(Engine.filters(source))), "revocation blocks an already cached source");
            JsonObject revoked = object(Engine.listSources(work.toString()));
            check(((JsonArray) revoked.get("sources")).isEmpty()
                    && ((JsonArray) revoked.get("failures")).size() == 1, "revoked source constructor is not reloaded");
            trust(work, inspected.packageName, inspected.signerSha256);
            check(ok(object(Engine.filters(source))), "explicit approval restores real source operations");
            policy(work, "[]", true);
            check(!ok(object(Engine.filters(source))), "content filtering also gates cached source operations");
            System.out.println("ENGINE TRUST CHECK PASS (" + checks + " checks)");
        } finally {
            try (var files = Files.walk(work)) {
                for (Path path : files.sorted(Comparator.reverseOrder()).toList()) Files.deleteIfExists(path);
            }
        }
    }

    private static void trust(Path work, String packageName, String signer) throws Exception {
        Files.writeString(work.resolve("extension-trust.json"),
                "{\"schemaVersion\":1,\"payload\":[{\"packageName\":\"" + packageName + "\",\"signer\":\"" + signer + "\"}]}", StandardCharsets.UTF_8);
    }
    private static void policy(Path work, String allowed, boolean apply) throws Exception {
        Files.writeString(work.resolve("source-policy.json"),
                "{\"schemaVersion\":1,\"payload\":{\"applyToInstalled\":" + apply + ",\"allowed\":" + allowed + "}}");
    }
    private static JsonObject object(String value) { return (JsonObject) JSON.parseToJsonElement(value); }
    private static String text(JsonObject object, String key) { return ((JsonPrimitive) object.get(key)).getContent(); }
    private static boolean ok(JsonObject object) { return "true".equals(text(object, "ok")); }
    private static void check(boolean value, String message) { checks++; if (!value) throw new AssertionError(message); }
    private static void denied(Action action, String message) throws Exception {
        try { action.run(); } catch (Exception expected) { checks++; return; }
        throw new AssertionError(message);
    }
    private interface Action { void run() throws Exception; }
}
