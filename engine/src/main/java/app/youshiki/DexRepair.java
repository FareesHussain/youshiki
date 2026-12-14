package app.youshiki;

import com.googlecode.d2j.Method;
import com.googlecode.d2j.node.DexClassNode;
import com.googlecode.d2j.node.DexFileNode;
import com.googlecode.d2j.node.DexMethodNode;
import com.googlecode.d2j.node.insn.DexStmtNode;
import com.googlecode.d2j.node.insn.MethodStmtNode;
import com.googlecode.d2j.node.insn.TypeStmtNode;
import com.googlecode.d2j.reader.DexFileReader;
import com.googlecode.d2j.reader.Op;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.Opcodes;
import org.objectweb.asm.Type;
import org.objectweb.asm.tree.AbstractInsnNode;
import org.objectweb.asm.tree.ClassNode;
import org.objectweb.asm.tree.InsnList;
import org.objectweb.asm.tree.InsnNode;
import org.objectweb.asm.tree.MethodInsnNode;
import org.objectweb.asm.tree.MethodNode;
import org.objectweb.asm.tree.TypeInsnNode;
import org.objectweb.asm.tree.VarInsnNode;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/**
 * Repairs one dex2jar 2.4.38 translation defect.
 *
 * <p>R8 can emit {@code new-instance X} followed by {@code invoke-direct Super.<init>}
 * when X has no constructor of its own. dex2jar 2.4.38 keeps only the constructor
 * owner and emits {@code NEW Super} instead of {@code NEW X}. If Super is abstract
 * the class fails with InstantiationError; if the object is later stored in an X
 * field the verifier fails with VerifyError.</p>
 *
 * <p>This class reads the source DEX, adds a synthetic constructor to X that calls
 * Super.&lt;init&gt;, and rewrites the NEW/INVOKESPECIAL pair to X. It changes only
 * the converted JAR. The APK and its DEX stay unchanged.</p>
 */
public final class DexRepair {
    private DexRepair() {}

    public static final class Stats {
        public final int dexSites;
        public final int patchedSites;
        public final int patchedClasses;
        public final int constructorsAdded;

        Stats(int dexSites, int patchedSites, int patchedClasses, int constructorsAdded) {
            this.dexSites = dexSites;
            this.patchedSites = patchedSites;
            this.patchedClasses = patchedClasses;
            this.constructorsAdded = constructorsAdded;
        }

        @Override
        public String toString() {
            return "dexSites=" + dexSites
                    + " patchedSites=" + patchedSites
                    + " patchedClasses=" + patchedClasses
                    + " ctorsAdded=" + constructorsAdded;
        }
    }

    private static final class DexSite {
        final String newType;
        final String owner;
        final String ctorDesc;

        DexSite(String newType, String owner, String ctorDesc) {
            this.newType = newType;
            this.owner = owner;
            this.ctorDesc = ctorDesc;
        }
    }

    private static final class ClassInfo {
        ClassNode node;
        String superName;
        List<String> interfaces = new ArrayList<>();
        boolean isInterface;
    }

    private static final Map<String, List<DexSite>> DEX_SITES = new LinkedHashMap<>();
    private static final Map<String, ClassInfo> CLASS_INFO = new LinkedHashMap<>();
    private static final Set<String> PATCHED_CLASSES = new LinkedHashSet<>();
    private static final List<String[]> ADDED = new ArrayList<>();

    public static Stats apply(Path dexJar, List<byte[]> dexFiles, Path outJar) throws IOException {
        DEX_SITES.clear();
        CLASS_INFO.clear();
        PATCHED_CLASSES.clear();
        ADDED.clear();

        collectDexSites(dexFiles);
        readJarClasses(dexJar);

        int dexSites = 0;
        int patchedSites = 0;
        int patchedClasses = 0;
        Map<String, byte[]> replaced = new LinkedHashMap<>();

        try (ZipFile zip = new ZipFile(dexJar.toFile())) {
            for (ZipEntry entry : Collections.list(zip.entries())) {
                if (!entry.getName().endsWith(".class")) {
                    continue;
                }
                String className = entry.getName().substring(0, entry.getName().length() - 6);
                ClassInfo info = CLASS_INFO.get(className);
                if (info == null) {
                    continue;
                }
                ClassNode node = info.node;
                if (node.methods == null) {
                    continue;
                }
                boolean changed = false;

                for (MethodNode method : new ArrayList<>(node.methods)) {
                    if (method.instructions == null) {
                        continue;
                    }
                    List<AbstractInsnNode[]> pairs = findConstructorPairs(method);
                    if (pairs.isEmpty()) {
                        continue;
                    }
                    String key = className + "#" + method.name + method.desc;
                    List<DexSite> sites = DEX_SITES.get(key);
                    if (sites == null) {
                        continue;
                    }
                    int limit = Math.min(sites.size(), pairs.size());
                    if (sites.size() != pairs.size()) {
                        System.err.println("[compat] repair: site count mismatch " + key
                                + " dex=" + sites.size() + " jar=" + pairs.size());
                    }
                    for (int i = 0; i < limit; i++) {
                        DexSite site = sites.get(i);
                        dexSites++;
                        TypeInsnNode newInsn = (TypeInsnNode) pairs.get(i)[0];
                        MethodInsnNode ctorInsn = (MethodInsnNode) pairs.get(i)[1];
                        String wanted = internalName(site.newType);
                        String owner = internalName(site.owner);
                        if (newInsn.desc.equals(wanted) && ctorInsn.owner.equals(wanted)) {
                            continue;
                        }
                        newInsn.desc = wanted;
                        ctorInsn.owner = wanted;
                        changed = true;
                        patchedSites++;
                        ensureConstructor(wanted, owner, ctorInsn.desc);
                    }
                }
                if (changed) {
                    PATCHED_CLASSES.add(className);
                    patchedClasses++;
                }
            }

            // dex2jar can keep a constructor call whose owner is not the class and not its
            // direct superclass: java/lang/Object for an obfuscated class, or an intermediate
            // ancestor after R8 removed a constructor. The JVM accepts only this(...) and the
            // direct super constructor, so rewrite the call to the direct superclass and add a
            // constructor there when it has none. MangaDex 1.6.0 and Mitaku 1.6.4 need this.
            for (Map.Entry<String, ClassInfo> entry : CLASS_INFO.entrySet()) {
                ClassInfo info = entry.getValue();
                if (info.node.superName == null
                        || info.node.superName.equals("java/lang/Object")
                        || info.node.methods == null) {
                    continue;
                }
                String className = info.node.name;
                String superName = info.node.superName;
                ClassInfo superInfo = CLASS_INFO.get(superName);
                String superSuper = superInfo != null && superInfo.node.superName != null
                        ? superInfo.node.superName
                        : "java/lang/Object";
                boolean changed = false;
                for (MethodNode method : info.node.methods) {
                    if (!method.name.equals("<init>") || method.instructions == null) {
                        continue;
                    }
                    for (AbstractInsnNode insn = method.instructions.getFirst(); insn != null; insn = insn.getNext()) {
                        if (!(insn instanceof MethodInsnNode call)
                                || call.getOpcode() != Opcodes.INVOKESPECIAL
                                || !call.name.equals("<init>")
                                || call.owner.equals(className)
                                || call.owner.equals(superName)
                                || Type.getArgumentTypes(call.desc).length != 0) {
                            continue;
                        }
                        AbstractInsnNode previous = insn.getPrevious();
                        if (!(previous instanceof VarInsnNode load)
                                || load.getOpcode() != Opcodes.ALOAD
                                || load.var != 0) {
                            continue;
                        }
                        call.owner = superName;
                        ensureConstructor(superName, superSuper, call.desc);
                        changed = true;
                        patchedSites++;
                    }
                }
                if (changed) {
                    PATCHED_CLASSES.add(entry.getKey());
                    patchedClasses++;
                }
            }

            for (String className : PATCHED_CLASSES) {
                ClassInfo info = CLASS_INFO.get(className);
                if (info == null) {
                    continue;
                }
                ClassWriter writer = new ClassWriter(ClassWriter.COMPUTE_FRAMES | ClassWriter.COMPUTE_MAXS) {
                    @Override
                    protected String getCommonSuperClass(String a, String b) {
                        return commonSuperClass(a, b);
                    }
                };
                info.node.accept(writer);
                replaced.put(className + ".class", writer.toByteArray());
            }

            try (OutputStream out = Files.newOutputStream(outJar);
                 ZipOutputStream zipOut = new ZipOutputStream(out)) {
                for (ZipEntry entry : Collections.list(zip.entries())) {
                    zipOut.putNextEntry(new ZipEntry(entry.getName()));
                    byte[] bytes = replaced.get(entry.getName());
                    if (bytes == null) {
                        try (InputStream in = zip.getInputStream(entry)) {
                            bytes = in.readAllBytes();
                        }
                    }
                    zipOut.write(bytes);
                    zipOut.closeEntry();
                }
            }
        }

        return new Stats(dexSites, patchedSites, patchedClasses, ADDED.size());
    }

    private static void collectDexSites(List<byte[]> dexFiles) throws IOException {
        for (byte[] dex : dexFiles) {
            DexFileReader reader = new DexFileReader(dex);
            DexFileNode file = new DexFileNode();
            reader.accept(file, 0);
            for (DexClassNode cls : file.clzs) {
                if (cls.methods == null) {
                    continue;
                }
                for (DexMethodNode method : cls.methods) {
                    if (method.codeNode == null) {
                        continue;
                    }
                    ArrayDeque<String> stack = new ArrayDeque<>();
                    List<DexSite> sites = null;
                    for (DexStmtNode stmt : method.codeNode.stmts) {
                        if (stmt instanceof TypeStmtNode typeStmt && typeStmt.op == Op.NEW_INSTANCE) {
                            stack.push(typeStmt.type);
                        } else if (stmt instanceof MethodStmtNode call
                                && call.method.getName().equals("<init>")
                                && (call.op == Op.INVOKE_DIRECT || call.op == Op.INVOKE_DIRECT_RANGE)) {
                            if (stack.isEmpty()) {
                                continue;
                            }
                            String newType = stack.pop();
                            // dex2jar's own pairing is always the constructor owner.
                            // Record every pair so JAR and DEX lists stay aligned.
                            if (sites == null) {
                                String key = internalName(cls.className) + "#"
                                        + method.method.getName() + method.method.getDesc();
                                sites = DEX_SITES.computeIfAbsent(key, k -> new ArrayList<>());
                            }
                            sites.add(new DexSite(newType, call.method.getOwner(), call.method.getDesc()));
                        }
                    }
                }
            }
        }
    }

    private static List<AbstractInsnNode[]> findConstructorPairs(MethodNode method) {
        List<AbstractInsnNode[]> pairs = new ArrayList<>();
        ArrayDeque<TypeInsnNode> stack = new ArrayDeque<>();
        for (AbstractInsnNode insn = method.instructions.getFirst(); insn != null; insn = insn.getNext()) {
            if (insn instanceof TypeInsnNode typeInsn && typeInsn.getOpcode() == Opcodes.NEW) {
                stack.push(typeInsn);
            } else if (insn instanceof MethodInsnNode call
                    && call.getOpcode() == Opcodes.INVOKESPECIAL
                    && call.name.equals("<init>")) {
                if (stack.isEmpty()) {
                    continue;
                }
                TypeInsnNode newInsn = stack.pop();
                pairs.add(new AbstractInsnNode[]{newInsn, call});
            }
        }
        return pairs;
    }

    private static void readJarClasses(Path jar) throws IOException {
        try (ZipFile zip = new ZipFile(jar.toFile())) {
            for (ZipEntry entry : Collections.list(zip.entries())) {
                if (!entry.getName().endsWith(".class")) {
                    continue;
                }
                try (InputStream in = zip.getInputStream(entry)) {
                    ClassReader reader = new ClassReader(in.readAllBytes());
                    ClassNode node = new ClassNode();
                    reader.accept(node, ClassReader.SKIP_FRAMES);
                    ClassInfo info = new ClassInfo();
                    info.node = node;
                    info.superName = node.superName;
                    info.interfaces = node.interfaces;
                    info.isInterface = (node.access & Opcodes.ACC_INTERFACE) != 0;
                    CLASS_INFO.put(node.name, info);
                }
            }
        }
    }

    private static void ensureConstructor(String className, String owner, String desc) {
        ClassInfo info = CLASS_INFO.get(className);
        if (info == null) {
            System.err.println("[compat] repair: missing class " + className);
            return;
        }
        for (MethodNode method : info.node.methods) {
            if (method.name.equals("<init>") && method.desc.equals(desc)) {
                return;
            }
        }
        MethodNode constructor = new MethodNode(
                Opcodes.ACC_PUBLIC | Opcodes.ACC_SYNTHETIC, "<init>", desc, null, null);
        InsnList code = new InsnList();
        code.add(new VarInsnNode(Opcodes.ALOAD, 0));
        int slot = 1;
        for (Type argument : Type.getArgumentTypes(desc)) {
            code.add(new VarInsnNode(argument.getOpcode(Opcodes.ILOAD), slot));
            slot += argument.getSize();
        }
        code.add(new MethodInsnNode(Opcodes.INVOKESPECIAL, owner, "<init>", desc, false));
        code.add(new InsnNode(Opcodes.RETURN));
        constructor.instructions = code;
        info.node.methods.add(constructor);
        PATCHED_CLASSES.add(className);
        ADDED.add(new String[]{className, owner, desc});
    }

    private static String internalName(String descriptorOrName) {
        if (descriptorOrName.startsWith("L") && descriptorOrName.endsWith(";")) {
            return descriptorOrName.substring(1, descriptorOrName.length() - 1);
        }
        return descriptorOrName;
    }

    private static String commonSuperClass(String a, String b) {
        if (a.equals(b)) {
            return a;
        }
        Set<String> aTypes = superTypes(a);
        Set<String> bTypes = superTypes(b);
        for (String type : aTypes) {
            if (bTypes.contains(type)) {
                return type;
            }
        }
        return "java/lang/Object";
    }

    private static Set<String> superTypes(String name) {
        Set<String> result = new LinkedHashSet<>();
        ArrayDeque<String> queue = new ArrayDeque<>();
        queue.add(name);
        while (!queue.isEmpty()) {
            String current = queue.poll();
            if (current == null || !result.add(current)) {
                continue;
            }
            ClassInfo info = CLASS_INFO.get(current);
            if (info != null) {
                if (info.superName != null) {
                    queue.add(info.superName);
                }
                queue.addAll(info.interfaces);
            } else {
                try {
                    Class<?> type = Class.forName(current.replace('/', '.'), false, DexRepair.class.getClassLoader());
                    if (type.getSuperclass() != null) {
                        queue.add(type.getSuperclass().getName().replace('.', '/'));
                    }
                    for (Class<?> iface : type.getInterfaces()) {
                        queue.add(iface.getName().replace('.', '/'));
                    }
                } catch (Throwable ignored) {
                    // Unknown classes are treated as Object for frame computation.
                }
            }
        }
        return result;
    }
}
