import org.objectweb.asm.*;
import org.objectweb.asm.tree.*;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.zip.*;

/** Builds a slim jar from a root class directory and a fat dependency jar. */
public final class ClosureBuilder {
    public static void main(String[] args) throws Exception {
        Path roots = Paths.get(args[0]);
        Path out = Paths.get(args[1]);
        Map<String, byte[]> classes = new LinkedHashMap<>();
        Map<String, byte[]> resources = new LinkedHashMap<>();
        for (int i = 2; i < args.length; i++) {
            try (ZipFile zip = new ZipFile(Paths.get(args[i]).toFile())) {
                for (ZipEntry entry : Collections.list(zip.entries())) {
                    if (entry.isDirectory()) continue;
                    byte[] bytes;
                    try (InputStream in = zip.getInputStream(entry)) { bytes = in.readAllBytes(); }
                    catch (IOException error) { System.err.println("skip unreadable " + entry.getName()); continue; }
                    String name = entry.getName();
                    if (name.endsWith(".class")) classes.putIfAbsent(name.substring(0, name.length() - 6), bytes);
                    else resources.putIfAbsent(name, bytes);
                }
            }
        }
        LinkedHashSet<String> needed = new LinkedHashSet<>();
        ArrayDeque<byte[]> queue = new ArrayDeque<>();
        try (var stream = Files.walk(roots)) {
            for (Path path : (Iterable<Path>) stream.filter(p -> p.toString().endsWith(".class")).sorted()::iterator) {
                byte[] bytes = Files.readAllBytes(path);
                try { ClassReader reader = new ClassReader(bytes); classes.put(reader.getClassName(), bytes); needed.add(reader.getClassName()); queue.add(bytes); }
                catch (Throwable error) { System.err.println("skip root " + path + " " + error); }
            }
        }
        String prefixes = System.getenv("CLOSURE_PREFIXES");
        if (prefixes != null && !prefixes.isBlank()) {
            for (String prefix : prefixes.split(",")) {
                String p = prefix.trim();
                for (Map.Entry<String, byte[]> entry : classes.entrySet()) {
                    if (entry.getKey().startsWith(p) && needed.add(entry.getKey())) {
                        queue.add(entry.getValue());
                    }
                }
            }
        }
        while (!queue.isEmpty()) {
            byte[] bytes = queue.poll();
            LinkedHashSet<String> refs = new LinkedHashSet<>();
            try { new ClassReader(bytes).accept(new RefVisitor(refs), 0); }
            catch (Throwable error) { System.err.println("skip dep " + error); continue; }
            for (String ref : refs) {
                if (ref == null || ref.startsWith("[")) continue;
                if (needed.add(ref)) {
                    byte[] dep = classes.get(ref);
                    if (dep != null) queue.add(dep);
                }
            }
        }
        Files.createDirectories(out.toAbsolutePath().getParent());
        String forbidden = System.getenv().getOrDefault("CLOSURE_FORBIDDEN",
                "java/sql/,java/awt/,javax/swing/,javax/imageio/,javax/sound/,java/applet/,java/net/http/,java/rmi/,javax/script/,jdk/jdi/,jdk/crypto/cryptoki/,javax/transaction/xa/");
        int dropped = 0;
        try (ZipOutputStream zip = new ZipOutputStream(Files.newOutputStream(out))) {
            for (String name : needed) {
                byte[] bytes = classes.get(name);
                if (bytes == null) continue;
                boolean blocked = false;
                for (String token : forbidden.split(",")) {
                    if (!token.isBlank() && contains(bytes, token.getBytes(java.nio.charset.StandardCharsets.UTF_8))) {
                        blocked = true;
                        break;
                    }
                }
                if (blocked) { dropped++; continue; }
                zip.putNextEntry(new ZipEntry(name + ".class"));
                zip.write(bytes);
                zip.closeEntry();
            }
            for (Map.Entry<String, byte[]> entry : resources.entrySet()) {
                String name = entry.getKey();
                if (name.startsWith("META-INF/versions/")) continue;
                boolean keep = name.contains("publicsuffix") || name.equals("r_values.ini") || name.equals("r_styles.ini") || name.equals("DebugProbesKt.bin")
                        || name.equals("META-INF/kotlinx_coroutines_core.version")
                        || name.startsWith("META-INF/services/")
                        || name.endsWith(".kotlin_module")
                        // kotlin-reflect reads these to resolve the Kotlin builtins, and a
                        // reflective serializer turns java.util.List into kotlin.collections.List
                        // through them. Without them: "Unresolved class: interface java.util.List".
                        || name.endsWith(".kotlin_builtins");
                if (!keep) continue;
                zip.putNextEntry(new ZipEntry(name));
                zip.write(entry.getValue());
                zip.closeEntry();
            }
        }
        System.out.println("closure classes=" + needed.size() + " dropped=" + dropped
                + " resources=" + resources.size() + " bytes=" + Files.size(out));
    }

    static boolean contains(byte[] haystack, byte[] needle) {
        outer:
        for (int i = 0; i + needle.length <= haystack.length; i++) {
            for (int j = 0; j < needle.length; j++) {
                if (haystack[i + j] != needle[j]) continue outer;
            }
            return true;
        }
        return false;
    }

    static final class RefVisitor extends ClassVisitor {
        final Set<String> refs;
        RefVisitor(Set<String> refs) { super(Opcodes.ASM9); this.refs = refs; }
        void add(String desc) {
            if (desc == null) return;
            if (desc.startsWith("L") && desc.endsWith(";")) { refs.add(desc.substring(1, desc.length() - 1)); return; }
            if (desc.startsWith("[")) { add(desc.substring(1)); return; }
            if (desc.startsWith("(")) {
                for (Type t : Type.getArgumentTypes(desc)) add(t.getDescriptor());
                add(Type.getReturnType(desc).getDescriptor());
                return;
            }
            if (desc.length() > 0 && desc.charAt(0) == 'L') refs.add(desc.substring(1));
        }
        @Override public void visit(int version, int access, String name, String signature, String superName, String[] interfaces) {
            if (superName != null) refs.add(superName);
            if (interfaces != null) refs.addAll(Arrays.asList(interfaces));
        }
        @Override public FieldVisitor visitField(int access, String name, String descriptor, String signature, Object value) { add(descriptor); return null; }
        @Override public MethodVisitor visitMethod(int access, String name, String descriptor, String signature, String[] exceptions) {
            add(descriptor);
            if (exceptions != null) refs.addAll(Arrays.asList(exceptions));
            return new MethodVisitor(Opcodes.ASM9) {
                @Override public void visitTypeInsn(int opcode, String type) { refs.add(type); }
                @Override public void visitFieldInsn(int opcode, String owner, String name, String descriptor) { refs.add(owner); add(descriptor); }
                @Override public void visitMethodInsn(int opcode, String owner, String name, String descriptor, boolean isInterface) { refs.add(owner); add(descriptor); }
                @Override public void visitInvokeDynamicInsn(String name, String descriptor, Handle bsm, Object... args) {
                    add(descriptor);
                    if (bsm != null) refs.add(bsm.getOwner());
                    for (Object arg : args) {
                        if (arg instanceof Type t) add(t.getDescriptor());
                        if (arg instanceof Handle h) refs.add(h.getOwner());
                    }
                }
                @Override public void visitLdcInsn(Object value) {
                    if (value instanceof Type t) add(t.getDescriptor());
                    if (value instanceof Handle h) refs.add(h.getOwner());
                }
                @Override public void visitMultiANewArrayInsn(String descriptor, int numDimensions) { add(descriptor); }
                @Override public void visitTryCatchBlock(Label start, Label end, Label handler, String type) { if (type != null) refs.add(type); }
                @Override public void visitLocalVariable(String name, String descriptor, String signature, Label start, Label end, int index) { add(descriptor); }
                @Override public AnnotationVisitor visitAnnotation(String descriptor, boolean visible) { add(descriptor); return null; }
                @Override public AnnotationVisitor visitParameterAnnotation(int parameter, String descriptor, boolean visible) { add(descriptor); return null; }
                @Override public void visitFrame(int type, int numLocal, Object[] local, int numStack, Object[] stack) {
                    if (local != null) for (Object o : local) if (o instanceof String s) refs.add(s);
                    if (stack != null) for (Object o : stack) if (o instanceof String s) refs.add(s);
                }
            };
        }
        @Override public void visitInnerClass(String name, String outerName, String innerName, int access) { refs.add(name); if (outerName != null) refs.add(outerName); }
        @Override public void visitOuterClass(String owner, String name, String descriptor) { refs.add(owner); }
        @Override public AnnotationVisitor visitAnnotation(String descriptor, boolean visible) { add(descriptor); return null; }
    }
}
