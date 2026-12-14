package app.youshiki;

import com.github.junrar.Archive;
import com.github.junrar.rarfile.FileHeader;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;

import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.Enumeration;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.CRC32;
import java.util.zip.Deflater;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

/**
 * Archive facade for the local source and CBZ downloads. Every input is untrusted.
 * One JSON object leaves this class; no exception crosses JNI.
 *
 * Operations: list, extract, zip, epub. Paths must stay inside workRoot.
 */
public final class EngineArchives {
    private static final int MAX_ENTRIES = 20_000;
    private static final long MAX_ENTRY_BYTES = 256L * 1024 * 1024;
    private static final long MAX_TOTAL_BYTES = 2L * 1024 * 1024 * 1024;
    private static final long MAX_RATIO = 200;
    private static final int MAX_XML_BYTES = 1024 * 1024;
    private static final int MAX_SPINE = 10_000;
    private static final int MAX_NAME = 1024;
    private static final Set<String> IMAGE_EXTENSIONS = Set.of(
            "jpg", "jpeg", "png", "gif", "webp", "bmp", "avif", "heif", "heic", "jxl");

    private EngineArchives() {}

    public static String dispatch(String operation, String path, String argument, String workRoot) {
        try {
            if (operation == null) throw new IllegalArgumentException("operation is required");
            if (workRoot == null || workRoot.isBlank()) {
                throw new IllegalArgumentException("workRoot is required");
            }
            Path root = Paths.get(workRoot).toAbsolutePath().normalize();
            if (!Files.isDirectory(root)) {
                throw new IllegalArgumentException("workRoot is not a directory");
            }
            String op = operation.trim().toLowerCase(Locale.ROOT);
            switch (op) {
                case "list":
                    return list(requireInside(root, path), "");
                case "extract":
                    return extract(requireInside(root, path), requireInside(root, argument));
                case "zip":
                    return zip(requireInside(root, path), requireInside(root, argument));
                case "epub":
                    return epub(requireInside(root, path));
                default:
                    throw new IllegalArgumentException("unknown archive operation: " + operation);
            }
        } catch (Throwable error) {
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("ok", false);
            out.put("error", describe(error));
            return toJson(out);
        }
    }

    // MARK: list

    private static String list(Path path, String ignored) throws IOException {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("path", path.toString());
        if (Files.isDirectory(path)) {
            List<Path> children;
            try (var stream = Files.list(path)) {
                children = stream.sorted(Comparator.comparing(p -> p.getFileName().toString())).toList();
            }
            if (children.size() > MAX_ENTRIES) throw new IOException("directory holds too many entries");
            List<Object> entries = new ArrayList<>();
            List<Path> pages = new ArrayList<>();
            for (Path child : children) {
                if (Files.isSymbolicLink(child)) continue;
                boolean directory = Files.isDirectory(child);
                long size = directory ? 0 : Files.size(child);
                boolean image = !directory && isImageName(child.getFileName().toString());
                Map<String, Object> entry = new LinkedHashMap<>();
                entry.put("name", child.getFileName().toString());
                entry.put("size", size);
                entry.put("compressedSize", size);
                entry.put("isDirectory", directory);
                entry.put("isImage", image);
                entries.add(entry);
                if (image) pages.add(child);
            }
            pages.sort(EngineArchives::compareNaturalPaths);
            out.put("kind", "directory");
            out.put("entries", entries);
            out.put("pages", pages.stream().map(p -> p.getFileName().toString()).toList());
            out.put("pageCount", pages.size());
            out.put("metadata", comicInfoFile(path.resolve("ComicInfo.xml")));
            return toJson(out);
        }
        if (!Files.isRegularFile(path)) throw new IOException("path is not a file or directory");
        String extension = extension(path.getFileName().toString());
        if (extension.equals("epub")) return epub(path);
        if (extension.equals("rar") || extension.equals("cbr")) return listRar(path);
        if (extension.equals("zip") || extension.equals("cbz")) return listZip(path);
        throw new IOException("unsupported archive format: " + extension);
    }

    private static String listZip(Path path) throws IOException {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("path", path.toString());
        out.put("kind", "zip");
        try (ZipFile zip = new ZipFile(path.toFile(), StandardCharsets.UTF_8)) {
            List<? extends ZipEntry> list = Collections.list(zip.entries());
            if (list.size() > MAX_ENTRIES) throw new IOException("archive holds too many entries");
            Set<String> names = new LinkedHashSet<>();
            List<Object> entries = new ArrayList<>();
            List<String> pages = new ArrayList<>();
            long total = 0;
            for (ZipEntry entry : list) {
                String name = safeName(entry.getName());
                if (!names.add(name)) throw new IOException("archive has duplicate entry " + name);
                boolean directory = entry.isDirectory();
                long size = Math.max(0, entry.getSize());
                if (!directory) {
                    if (size > MAX_ENTRY_BYTES) throw new IOException("entry is too large: " + name);
                    total += size <= 0 ? 0 : size;
                    if (total > MAX_TOTAL_BYTES) throw new IOException("archive expands past the limit");
                }
                Map<String, Object> row = entryJson(name, size, Math.max(0, entry.getCompressedSize()), directory);
                entries.add(row);
                if (!directory && isImageName(name)) pages.add(name);
            }
            pages.sort(EngineArchives::compareNatural);
            out.put("entries", entries);
            out.put("pages", pages);
            out.put("pageCount", pages.size());
            out.put("metadata", comicInfo(zip));
            return toJson(out);
        }
    }

    private static String listRar(Path path) throws IOException {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("path", path.toString());
        out.put("kind", "rar");
        try (Archive archive = new Archive(path.toFile())) {
            if (archive.isEncrypted()) throw new IOException("encrypted archives are not supported");
            List<FileHeader> headers = archive.getFileHeaders();
            if (headers.size() > MAX_ENTRIES) throw new IOException("archive holds too many entries");
            Set<String> names = new LinkedHashSet<>();
            List<Object> entries = new ArrayList<>();
            List<String> pages = new ArrayList<>();
            long total = 0;
            for (FileHeader header : headers) {
                if (!header.isFileHeader() || header.isDirectory()) continue;
                if (header.isEncrypted()) throw new IOException("encrypted archives are not supported");
                String name = safeName(header.getFileName());
                if (!names.add(name)) throw new IOException("archive has duplicate entry " + name);
                long size = Math.max(0, header.getFullUnpackSize());
                if (size > MAX_ENTRY_BYTES) throw new IOException("entry is too large: " + name);
                total += size;
                if (total > MAX_TOTAL_BYTES) throw new IOException("archive expands past the limit");
                entries.add(entryJson(name, size, Math.max(0, header.getFullPackSize()), false));
                if (isImageName(name)) pages.add(name);
            }
            pages.sort(EngineArchives::compareNatural);
            out.put("entries", entries);
            out.put("pages", pages);
            out.put("pageCount", pages.size());
            out.put("metadata", comicInfoRar(archive));
            return toJson(out);
        } catch (com.github.junrar.exception.RarException error) {
            throw new IOException("cannot read the RAR archive: " + error.getMessage(), error);
        }
    }

    // MARK: epub

    private static String epub(Path path) throws IOException {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("path", path.toString());
        out.put("kind", "epub");
        try (ZipFile zip = new ZipFile(path.toFile(), StandardCharsets.UTF_8)) {
            List<? extends ZipEntry> list = Collections.list(zip.entries());
            if (list.size() > MAX_ENTRIES) throw new IOException("epub holds too many entries");
            Set<String> names = new LinkedHashSet<>();
            List<Object> entries = new ArrayList<>();
            long total = 0;
            for (ZipEntry entry : list) {
                String name = safeName(entry.getName());
                if (!names.add(name)) throw new IOException("epub has duplicate entry " + name);
                long size = Math.max(0, entry.getSize());
                if (!entry.isDirectory()) {
                    if (size > MAX_ENTRY_BYTES) throw new IOException("entry is too large: " + name);
                    total += size;
                    if (total > MAX_TOTAL_BYTES) throw new IOException("epub expands past the limit");
                }
                entries.add(entryJson(name, size, Math.max(0, entry.getCompressedSize()), entry.isDirectory()));
            }
            Map<String, Object> metadata = new LinkedHashMap<>();
            String packagePath = epubPackagePath(zip);
            Document packageDocument = parseXml(readEntry(zip, packagePath, MAX_XML_BYTES));
            Map<String, String> manifest = new LinkedHashMap<>();
            Map<String, String> mediaTypes = new LinkedHashMap<>();
            NodeList items = packageDocument.getElementsByTagName("item");
            for (int i = 0; i < items.getLength(); i++) {
                Element item = (Element) items.item(i);
                String id = item.getAttribute("id");
                String href = item.getAttribute("href");
                if (!id.isEmpty() && !href.isEmpty()) {
                    manifest.put(id, href);
                    mediaTypes.put(id, item.getAttribute("media-type"));
                }
            }
            String base = parent(packagePath);
            List<String> pages = epubPages(zip);
            metadata.put("title", firstText(packageDocument, "title"));
            metadata.put("author", firstText(packageDocument, "creator"));
            metadata.put("publisher", firstText(packageDocument, "publisher"));
            metadata.put("description", firstText(packageDocument, "description"));
            metadata.put("date", firstText(packageDocument, "date"));
            String cover = epubCover(packageDocument, manifest, mediaTypes);
            if (cover != null) metadata.put("cover", resolve(base, cover));
            out.put("entries", entries);
            out.put("pages", pages);
            out.put("pageCount", pages.size());
            out.put("metadata", metadata);
            return toJson(out);
        }
    }

    private static List<String> epubPageOrder(Path path) throws IOException {
        try (ZipFile zip = new ZipFile(path.toFile(), StandardCharsets.UTF_8)) {
            return epubPages(zip);
        }
    }

    private static List<String> epubPages(ZipFile zip) throws IOException {
        String packagePath = epubPackagePath(zip);
        Document packageDocument = parseXml(readEntry(zip, packagePath, MAX_XML_BYTES));
        Map<String, String> manifest = new LinkedHashMap<>();
        Map<String, String> mediaTypes = new LinkedHashMap<>();
        NodeList items = packageDocument.getElementsByTagName("item");
        for (int i = 0; i < items.getLength(); i++) {
            Element item = (Element) items.item(i);
            String id = item.getAttribute("id");
            String href = item.getAttribute("href");
            if (!id.isEmpty() && !href.isEmpty()) {
                manifest.put(id, href);
                mediaTypes.put(id, item.getAttribute("media-type"));
            }
        }
        String base = parent(packagePath);
        List<String> pages = new ArrayList<>();
        NodeList spine = packageDocument.getElementsByTagName("itemref");
        int spineCount = Math.min(spine.getLength(), MAX_SPINE);
        for (int i = 0; i < spineCount; i++) {
            String idref = ((Element) spine.item(i)).getAttribute("idref");
            String href = manifest.get(idref);
            if (href == null) continue;
            String pagePath = resolve(base, href);
            String media = mediaTypes.getOrDefault(idref, "");
            if (!media.contains("xhtml") && !media.contains("html")) continue;
            byte[] pageBytes = readEntry(zip, pagePath, MAX_XML_BYTES);
            if (pageBytes == null) continue;
            for (String source : imageSources(pageBytes)) {
                String resolved = resolve(parent(pagePath), source);
                if (zip.getEntry(resolved) != null) pages.add(resolved);
            }
        }
        if (pages.isEmpty()) {
            for (Map.Entry<String, String> item : manifest.entrySet()) {
                String href = resolve(base, item.getValue());
                if (isImageName(href) && zip.getEntry(href) != null) pages.add(href);
            }
            pages.sort(EngineArchives::compareNatural);
        }
        return pages;
    }

    private static String epubPackagePath(ZipFile zip) throws IOException {
        byte[] container = readEntry(zip, "META-INF/container.xml", MAX_XML_BYTES);
        if (container != null) {
            Document document = parseXml(container);
            NodeList roots = document.getElementsByTagName("rootfile");
            if (roots.getLength() > 0) {
                String path = ((Element) roots.item(0)).getAttribute("full-path");
                if (path != null && !path.isBlank()) return safeName(path);
            }
        }
        return "OEBPS/content.opf";
    }

    private static String epubCover(Document document, Map<String, String> manifest,
                                    Map<String, String> mediaTypes) {
        NodeList metas = document.getElementsByTagName("meta");
        for (int i = 0; i < metas.getLength(); i++) {
            Element meta = (Element) metas.item(i);
            if ("cover".equalsIgnoreCase(meta.getAttribute("name"))) {
                String id = meta.getAttribute("content");
                if (manifest.containsKey(id)) return manifest.get(id);
            }
        }
        for (Map.Entry<String, String> item : manifest.entrySet()) {
            if (mediaTypes.getOrDefault(item.getKey(), "").startsWith("image/")) return item.getValue();
        }
        return null;
    }

    private static List<String> imageSources(byte[] document) {
        List<String> result = new ArrayList<>();
        Document parsed = tryParseXml(document);
        if (parsed != null) {
            collectAttribute(parsed, "img", "src", result);
            collectAttribute(parsed, "image", "xlink:href", result);
            collectAttribute(parsed, "image", "href", result);
            return result;
        }
        // Broken XHTML: read attributes without resolving entities.
        String text = new String(document, StandardCharsets.UTF_8);
        int index = 0;
        while ((index = text.indexOf("<img", index)) >= 0 || (index = text.indexOf("<image", index)) >= 0) {
            int end = text.indexOf('>', index);
            if (end < 0) break;
            String tag = text.substring(index, end);
            String source = attribute(tag, "src");
            if (source == null) source = attribute(tag, "xlink:href");
            if (source == null) source = attribute(tag, "href");
            if (source != null) result.add(source);
            index = end + 1;
        }
        return result;
    }

    private static void collectAttribute(Document document, String tag, String name, List<String> out) {
        NodeList nodes = document.getElementsByTagName(tag);
        for (int i = 0; i < nodes.getLength(); i++) {
            Element element = (Element) nodes.item(i);
            String value = element.getAttribute(name);
            if (value.isEmpty()) value = element.getAttributeNS("http://www.w3.org/1999/xlink", "href");
            if (!value.isEmpty()) out.add(value);
        }
    }

    private static String attribute(String tag, String name) {
        String needle = name + "=";
        int index = tag.indexOf(needle);
        if (index < 0) return null;
        int quote = index + needle.length();
        if (quote >= tag.length()) return null;
        char separator = tag.charAt(quote);
        if (separator != '"' && separator != '\'') return null;
        int end = tag.indexOf(separator, quote + 1);
        if (end < 0) return null;
        return tag.substring(quote + 1, end);
    }

    private static String firstText(Document document, String localName) {
        NodeList nodes = document.getElementsByTagNameNS("*", localName);
        if (nodes.getLength() == 0) nodes = document.getElementsByTagName(localName);
        if (nodes.getLength() == 0) return "";
        String text = nodes.item(0).getTextContent();
        return text == null ? "" : text.trim();
    }

    // MARK: extract

    private static String extract(Path archivePath, Path destination) throws IOException {
        if (Files.isDirectory(archivePath)) return extractDirectory(archivePath, destination);
        String extension = extension(archivePath.getFileName().toString());
        Map<String, Object> out;
        if (extension.equals("rar") || extension.equals("cbr")) {
            out = extractRar(archivePath, destination);
        } else if (extension.equals("zip") || extension.equals("cbz") || extension.equals("epub")) {
            out = extractZip(archivePath, destination);
            if (extension.equals("epub")) {
                List<String> order = epubPageOrder(archivePath);
                out.put("pages", order);
                out.put("pageCount", order.size());
            }
        } else {
            throw new IOException("unsupported archive format: " + extension);
        }
        out.put("ok", true);
        out.put("root", destination.toString());
        return toJson(out);
    }

    private static String extractDirectory(Path source, Path destination) throws IOException {
        prepareDestination(source, destination);
        List<Path> images = new ArrayList<>();
        try (var stream = Files.list(source)) {
            for (Path child : stream.toList()) {
                if (Files.isSymbolicLink(child) || !Files.isRegularFile(child)
                        || !isImageName(child.getFileName().toString())) continue;
                if (!isImage(child)) continue;
                Path target = destination.resolve(child.getFileName().toString());
                Files.copy(child, target, StandardCopyOption.REPLACE_EXISTING);
                images.add(target);
            }
        }
        images.sort(EngineArchives::compareNaturalPaths);
        Map<String, Object> out = new LinkedHashMap<>();
        List<Object> entries = new ArrayList<>();
        for (Path image : images) entries.add(extractedJson(source.relativize(image).toString(), image));
        out.put("entries", entries);
        out.put("pages", images.stream().map(p -> source.relativize(p).toString()).toList());
        out.put("pageCount", images.size());
        return toJson(out);
    }

    private static Map<String, Object> extractZip(Path archivePath, Path destination) throws IOException {
        prepareDestination(archivePath, destination);
        try (ZipFile zip = new ZipFile(archivePath.toFile(), StandardCharsets.UTF_8)) {
            List<? extends ZipEntry> list = Collections.list(zip.entries());
            if (list.size() > MAX_ENTRIES) throw new IOException("archive holds too many entries");
            Set<String> names = new LinkedHashSet<>();
            List<Path> images = new ArrayList<>();
            List<Object> entries = new ArrayList<>();
            long total = 0;
            for (ZipEntry entry : list) {
                String name = safeName(entry.getName());
                if (!names.add(name)) throw new IOException("archive has duplicate entry " + name);
                if (entry.isDirectory() || !isImageName(name)) continue;
                long declared = entry.getSize();
                if (declared > MAX_ENTRY_BYTES) throw new IOException("entry is too large: " + name);
                Path target = resolveEntry(destination, name);
                Files.createDirectories(target.getParent());
                try (InputStream input = zip.getInputStream(entry);
                     OutputStream output = Files.newOutputStream(target, StandardOpenOption.CREATE_NEW)) {
                    long written = copyBounded(input, output, MAX_ENTRY_BYTES);
                    total += written;
                    if (total > MAX_TOTAL_BYTES) throw new IOException("archive expands past the limit");
                    long compressed = entry.getCompressedSize();
                    if (compressed > 0 && written / compressed > MAX_RATIO) {
                        throw new IOException("entry compression ratio is unsafe: " + name);
                    }
                    if (declared > 0 && written != declared) {
                        throw new IOException("entry size does not match the header: " + name);
                    }
                }
                if (!isImage(target)) {
                    Files.deleteIfExists(target);
                    throw new IOException("entry is not an image: " + name);
                }
                images.add(target);
                entries.add(extractedJson(name, target));
            }
            images.sort(Comparator.comparing(p -> destination.relativize(p).toString(), EngineArchives::compareNatural));
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("entries", entries);
            out.put("pages", images.stream().map(p -> destination.relativize(p).toString().replace('\\', '/')).toList());
            out.put("pageCount", images.size());
            return out;
        }
    }

    private static Map<String, Object> extractRar(Path archivePath, Path destination) throws IOException {
        prepareDestination(archivePath, destination);
        try (Archive archive = new Archive(archivePath.toFile())) {
            if (archive.isEncrypted()) throw new IOException("encrypted archives are not supported");
            List<FileHeader> headers = archive.getFileHeaders();
            if (headers.size() > MAX_ENTRIES) throw new IOException("archive holds too many entries");
            Set<String> names = new LinkedHashSet<>();
            List<Path> images = new ArrayList<>();
            List<Object> entries = new ArrayList<>();
            long total = 0;
            for (FileHeader header : headers) {
                if (!header.isFileHeader() || header.isDirectory()) continue;
                if (header.isEncrypted()) throw new IOException("encrypted archives are not supported");
                String name = safeName(header.getFileName());
                if (!names.add(name)) throw new IOException("archive has duplicate entry " + name);
                if (!isImageName(name)) continue;
                long declared = header.getFullUnpackSize();
                if (declared > MAX_ENTRY_BYTES) throw new IOException("entry is too large: " + name);
                Path target = resolveEntry(destination, name);
                Files.createDirectories(target.getParent());
                long written;
                try (OutputStream output = Files.newOutputStream(target, StandardOpenOption.CREATE_NEW);
                     BoundedOutputStream bounded = new BoundedOutputStream(output, MAX_ENTRY_BYTES)) {
                    archive.extractFile(header, bounded);
                    bounded.flush();
                    written = bounded.written;
                }
                total += written;
                if (total > MAX_TOTAL_BYTES) throw new IOException("archive expands past the limit");
                long compressed = Math.max(0, header.getFullPackSize());
                if (compressed > 0 && written / compressed > MAX_RATIO) {
                    throw new IOException("entry compression ratio is unsafe: " + name);
                }
                if (declared > 0 && written != declared) {
                    throw new IOException("entry size does not match the header: " + name);
                }
                if (!isImage(target)) {
                    Files.deleteIfExists(target);
                    throw new IOException("entry is not an image: " + name);
                }
                images.add(target);
                entries.add(extractedJson(name, target));
            }
            images.sort(Comparator.comparing(p -> destination.relativize(p).toString(), EngineArchives::compareNatural));
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("entries", entries);
            out.put("pages", images.stream().map(p -> destination.relativize(p).toString().replace('\\', '/')).toList());
            out.put("pageCount", images.size());
            return out;
        } catch (com.github.junrar.exception.RarException error) {
            throw new IOException("cannot read the RAR archive: " + error.getMessage(), error);
        }
    }

    private static void prepareDestination(Path source, Path destination) throws IOException {
        if (Files.exists(destination)) {
            if (!Files.isDirectory(destination)) throw new IOException("destination is not a directory");
            try (var stream = Files.list(destination)) {
                if (stream.findAny().isPresent()) {
                    throw new IOException("destination is not empty");
                }
            }
        } else {
            Files.createDirectories(destination);
        }
        if (destination.toRealPath().startsWith(source.toRealPath()) || source.toRealPath().startsWith(destination.toRealPath())) {
            throw new IOException("destination overlaps the source");
        }
    }

    // MARK: zip

    private static String zip(Path source, Path destination) throws IOException {
        if (!Files.isDirectory(source)) throw new IOException("zip source is not a directory");
        if (Files.exists(destination)) throw new IOException("destination already exists");
        Path parent = destination.getParent();
        if (parent == null || !Files.isDirectory(parent)) {
            throw new IOException("destination parent does not exist");
        }
        List<Path> files = new ArrayList<>();
        long total = 0;
        try (var stream = Files.walk(source)) {
            for (Path file : stream.toList()) {
                if (!Files.isRegularFile(file)) continue;
                if (Files.isSymbolicLink(file)) continue;
                String relative = source.relativize(file).toString().replace('\\', '/');
                if (relative.startsWith(".") || relative.contains("/.")) continue;
                if (relative.startsWith("__MACOSX/")) continue;
                String name = safeName(relative);
                long size = Files.size(file);
                if (size > MAX_ENTRY_BYTES) throw new IOException("file is too large: " + name);
                total += size;
                if (total > MAX_TOTAL_BYTES) throw new IOException("directory holds too much data");
                files.add(file);
                if (files.size() > MAX_ENTRIES) throw new IOException("directory holds too many files");
            }
        }
        files.sort(Comparator.comparing(p -> source.relativize(p).toString().replace('\\', '/'),
                EngineArchives::compareNatural));
        Path temp = parent.resolve(destination.getFileName().toString() + ".tmp");
        Files.deleteIfExists(temp);
        try {
            try (ZipOutputStream out = new ZipOutputStream(
                    Files.newOutputStream(temp, StandardOpenOption.CREATE_NEW))) {
                out.setLevel(Deflater.DEFAULT_COMPRESSION);
                byte[] buffer = new byte[64 * 1024];
                long stamp = LocalDateTime.of(1980, 1, 1, 0, 0).toInstant(ZoneOffset.UTC).toEpochMilli();
                for (Path file : files) {
                    String name = source.relativize(file).toString().replace('\\', '/');
                    ZipEntry entry = new ZipEntry(name);
                    entry.setTime(stamp);
                    out.putNextEntry(entry);
                    try (InputStream input = Files.newInputStream(file)) {
                        int read;
                        while ((read = input.read(buffer)) > 0) out.write(buffer, 0, read);
                    }
                    out.closeEntry();
                }
            }
            Files.move(temp, destination, StandardCopyOption.ATOMIC_MOVE);
        } catch (Throwable error) {
            Files.deleteIfExists(temp);
            throw error;
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("ok", true);
        out.put("path", destination.toString());
        out.put("entries", files.size());
        out.put("bytes", Files.size(destination));
        return toJson(out);
    }

    // MARK: ComicInfo

    private static Object comicInfoFile(Path file) {
        try {
            if (!Files.isRegularFile(file)) return null;
            if (Files.size(file) > MAX_XML_BYTES) return null;
            return comicInfo(Files.readAllBytes(file));
        } catch (Throwable error) {
            return null;
        }
    }

    private static Object comicInfo(ZipFile zip) {
        byte[] data = readEntry(zip, "ComicInfo.xml", MAX_XML_BYTES);
        if (data == null) {
            // Some archives use a different case.
            for (ZipEntry entry : Collections.list(zip.entries())) {
                if (entry.getName().equalsIgnoreCase("ComicInfo.xml")) {
                    data = readEntry(zip, entry.getName(), MAX_XML_BYTES);
                    break;
                }
            }
        }
        return comicInfo(data);
    }

    private static Object comicInfoRar(Archive archive) {
        try {
            for (FileHeader header : archive.getFileHeaders()) {
                if (header.isFileHeader() && !header.isDirectory()
                        && header.getFileName().equalsIgnoreCase("ComicInfo.xml")) {
                    ByteArrayOutputStream output = new ByteArrayOutputStream();
                    try (BoundedOutputStream bounded = new BoundedOutputStream(output, MAX_XML_BYTES)) {
                        archive.extractFile(header, bounded);
                    }
                    return comicInfo(output.toByteArray());
                }
            }
        } catch (Throwable ignored) {
        }
        return null;
    }

    private static Object comicInfo(byte[] data) {
        if (data == null) return null;
        Document document = tryParseXml(data);
        if (document == null) return null;
        Map<String, Object> metadata = new LinkedHashMap<>();
        putText(metadata, "title", document, "Title");
        putText(metadata, "series", document, "Series");
        putText(metadata, "number", document, "Number");
        putText(metadata, "volume", document, "Volume");
        putText(metadata, "author", document, "Writer");
        putText(metadata, "artist", document, "Penciller");
        putText(metadata, "description", document, "Summary");
        putText(metadata, "publisher", document, "Publisher");
        putText(metadata, "translator", document, "Translator");
        putText(metadata, "genre", document, "Genre");
        putText(metadata, "language", document, "LanguageISO");
        putText(metadata, "web", document, "Web");
        putText(metadata, "year", document, "Year");
        putText(metadata, "month", document, "Month");
        putText(metadata, "day", document, "Day");
        putText(metadata, "pageCount", document, "PageCount");
        return metadata;
    }

    private static void putText(Map<String, Object> out, String key, Document document, String tag) {
        String text = firstText(document, tag);
        if (!text.isEmpty()) out.put(key, text);
    }

    // MARK: XML

    private static Document parseXml(byte[] data) throws IOException {
        Document document = tryParseXml(data);
        if (document == null) throw new IOException("cannot read the XML document");
        return document;
    }

    private static Document tryParseXml(byte[] data) {
        if (data == null || data.length == 0 || data.length > MAX_XML_BYTES) return null;
        try {
            DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
            factory.setNamespaceAware(true);
            factory.setXIncludeAware(false);
            factory.setExpandEntityReferences(false);
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            factory.setFeature("http://xml.org/sax/features/external-general-entities", false);
            factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
            factory.setFeature("http://apache.org/xml/features/nonvalidating/load-external-dtd", false);
            factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "");
            factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
            DocumentBuilder builder = factory.newDocumentBuilder();
            builder.setEntityResolver((publicId, systemId) -> new InputSource(new ByteArrayInputStream(new byte[0])));
            return builder.parse(new ByteArrayInputStream(data));
        } catch (Throwable error) {
            return null;
        }
    }

    private static byte[] readEntry(ZipFile zip, String name, int limit) {
        ZipEntry entry = zip.getEntry(name);
        if (entry == null || entry.isDirectory()) return null;
        long size = entry.getSize();
        if (size > limit) return null;
        try (InputStream input = zip.getInputStream(entry);
             ByteArrayOutputStream output = new ByteArrayOutputStream()) {
            if (copyBounded(input, output, limit) < 0) return null;
            return output.toByteArray();
        } catch (IOException error) {
            return null;
        }
    }

    // MARK: Paths and names

    private static Path requireInside(Path root, String value) throws IOException {
        if (value == null || value.isBlank()) throw new IOException("path is required");
        Path path = Paths.get(value).toAbsolutePath().normalize();
        Path realRoot = root.toRealPath();
        Path real;
        if (Files.exists(path)) {
            real = path.toRealPath();
        } else {
            Path parent = path.getParent();
            if (parent == null || !Files.exists(parent)) throw new IOException("path does not exist");
            real = parent.toRealPath().resolve(path.getFileName()).normalize();
        }
        if (!real.startsWith(realRoot) && !real.equals(realRoot)) {
            throw new IOException("path is outside the work root");
        }
        return real;
    }

    private static Path resolveEntry(Path destination, String name) throws IOException {
        Path target = destination.resolve(name).normalize();
        Path root = destination.toAbsolutePath().normalize();
        if (!target.toAbsolutePath().normalize().startsWith(root)) {
            throw new IOException("entry escapes the destination: " + name);
        }
        return target;
    }

    private static String safeName(String raw) throws IOException {
        if (raw == null) throw new IOException("archive entry has no name");
        String name = raw.replace('\\', '/');
        if (name.isEmpty() || name.length() > MAX_NAME) throw new IOException("archive entry name is invalid");
        if (name.startsWith("/") || name.contains("\0")) throw new IOException("archive entry name is unsafe");
        if (name.matches("^[A-Za-z]:.*")) throw new IOException("archive entry name is unsafe");
        List<String> parts = new ArrayList<>();
        for (String part : name.split("/")) {
            if (part.isEmpty() || part.equals(".")) continue;
            if (part.equals("..")) throw new IOException("archive entry escapes the archive: " + raw);
            parts.add(part);
        }
        if (parts.isEmpty()) throw new IOException("archive entry name is empty");
        return String.join("/", parts);
    }

    private static String extension(String name) {
        int dot = name.lastIndexOf('.');
        return dot < 0 || dot == name.length() - 1 ? "" : name.substring(dot + 1).toLowerCase(Locale.ROOT);
    }

    private static boolean isImageName(String name) {
        return IMAGE_EXTENSIONS.contains(extension(name));
    }

    private static boolean isImage(Path file) {
        try (InputStream input = Files.newInputStream(file)) {
            byte[] head = input.readNBytes(12);
            if (head.length >= 2 && (head[0] & 0xff) == 0xff && (head[1] & 0xff) == 0xd8) return true; // JPEG
            if (head.length >= 8 && (head[0] & 0xff) == 0x89 && head[1] == 'P' && head[2] == 'N' && head[3] == 'G') {
                return true;
            }
            if (head.length >= 3 && head[0] == 'G' && head[1] == 'I' && head[2] == 'F') return true;
            if (head.length >= 2 && head[0] == 'B' && head[1] == 'M') return true;
            if (head.length >= 12 && head[0] == 'R' && head[1] == 'I' && head[2] == 'F' && head[3] == 'F'
                    && head[8] == 'W' && head[9] == 'E' && head[10] == 'B' && head[11] == 'P') return true;
            if (head.length >= 12 && head[4] == 'f' && head[5] == 't' && head[6] == 'y' && head[7] == 'p') return true; // AVIF/HEIF
            if (head.length >= 2 && (head[0] & 0xff) == 0xff && (head[1] & 0xff) == 0x0a) return true; // JXL
            return false;
        } catch (IOException error) {
            return false;
        }
    }

    private static String parent(String path) {
        int slash = path.lastIndexOf('/');
        return slash < 0 ? "" : path.substring(0, slash);
    }

    private static String resolve(String base, String relative) throws IOException {
        String value = relative.replace('\\', '/');
        int query = value.indexOf('?');
        if (query >= 0) value = value.substring(0, query);
        int fragment = value.indexOf('#');
        if (fragment >= 0) value = value.substring(0, fragment);
        if (value.startsWith("/")) value = value.substring(1);
        String joined = base.isEmpty() ? value : base + "/" + value;
        return safeName(joined);
    }

    private static long copyBounded(InputStream input, OutputStream output, long limit) throws IOException {
        byte[] buffer = new byte[64 * 1024];
        long total = 0;
        int read;
        while ((read = input.read(buffer)) > 0) {
            total += read;
            if (total > limit) throw new IOException("entry expands past the limit");
            output.write(buffer, 0, read);
        }
        return total;
    }

    private static Map<String, Object> entryJson(String name, long size, long compressed, boolean directory) {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("name", name);
        row.put("size", size);
        row.put("compressedSize", compressed);
        row.put("isDirectory", directory);
        row.put("isImage", !directory && isImageName(name));
        return row;
    }

    private static Map<String, Object> extractedJson(String name, Path path) throws IOException {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("name", name.replace('\\', '/'));
        row.put("path", path.toAbsolutePath().toString());
        row.put("size", Files.size(path));
        return row;
    }

    private static int compareNaturalPaths(Path left, Path right) {
        return compareNatural(left.toString().replace('\\', '/'), right.toString().replace('\\', '/'));
    }

    private static int compareNatural(String left, String right) {
        int i = 0;
        int j = 0;
        while (i < left.length() && j < right.length()) {
            char a = left.charAt(i);
            char b = right.charAt(j);
            if (Character.isDigit(a) && Character.isDigit(b)) {
                int startA = i;
                int startB = j;
                while (i < left.length() && Character.isDigit(left.charAt(i))) i++;
                while (j < right.length() && Character.isDigit(right.charAt(j))) j++;
                String numberA = left.substring(startA, i).replaceFirst("^0+(?=\\d)", "");
                String numberB = right.substring(startB, j).replaceFirst("^0+(?=\\d)", "");
                if (numberA.length() != numberB.length()) return numberA.length() - numberB.length();
                int compared = numberA.compareTo(numberB);
                if (compared != 0) return compared;
                continue;
            }
            char lowerA = Character.toLowerCase(a);
            char lowerB = Character.toLowerCase(b);
            if (lowerA != lowerB) return lowerA - lowerB;
            i++;
            j++;
        }
        return (left.length() - i) - (right.length() - j);
    }

    private static final class BoundedOutputStream extends OutputStream {
        private final OutputStream delegate;
        private final long limit;
        long written;

        BoundedOutputStream(OutputStream delegate, long limit) {
            this.delegate = delegate;
            this.limit = limit;
        }

        @Override
        public void write(int value) throws IOException {
            written++;
            if (written > limit) throw new IOException("entry expands past the limit");
            delegate.write(value);
        }

        @Override
        public void write(byte[] data, int offset, int length) throws IOException {
            written += length;
            if (written > limit) throw new IOException("entry expands past the limit");
            delegate.write(data, offset, length);
        }

        @Override
        public void flush() throws IOException {
            delegate.flush();
        }

        @Override
        public void close() throws IOException {
            delegate.close();
        }
    }

    // MARK: JSON

    private static String describe(Throwable error) {
        String message = error.getMessage();
        return message == null || message.isBlank()
                ? error.getClass().getSimpleName()
                : message;
    }

    static String toJson(Object value) {
        StringBuilder out = new StringBuilder(256);
        writeJson(out, value);
        return out.toString();
    }

    @SuppressWarnings("unchecked")
    private static void writeJson(StringBuilder out, Object value) {
        if (value == null) {
            out.append("null");
        } else if (value instanceof String text) {
            quote(out, text);
        } else if (value instanceof Boolean || value instanceof Integer || value instanceof Long
                || value instanceof Short || value instanceof Byte) {
            out.append(value);
        } else if (value instanceof Number number) {
            double parsed = number.doubleValue();
            if (!Double.isFinite(parsed)) {
                out.append('0');
            } else {
                out.append(number);
            }
        } else if (value instanceof Map<?, ?> map) {
            out.append('{');
            boolean first = true;
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                if (!first) out.append(',');
                first = false;
                quote(out, String.valueOf(entry.getKey()));
                out.append(':');
                writeJson(out, entry.getValue());
            }
            out.append('}');
        } else if (value instanceof Iterable<?> list) {
            out.append('[');
            boolean first = true;
            for (Object item : list) {
                if (!first) out.append(',');
                first = false;
                writeJson(out, item);
            }
            out.append(']');
        } else {
            quote(out, String.valueOf(value));
        }
    }

    private static void quote(StringBuilder out, String text) {
        out.append('"');
        for (int i = 0; i < text.length(); i++) {
            char value = text.charAt(i);
            switch (value) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\n' -> out.append("\\n");
                case '\r' -> out.append("\\r");
                case '\t' -> out.append("\\t");
                default -> {
                    if (value < 0x20) {
                        out.append(String.format("\\u%04x", (int) value));
                    } else {
                        out.append(value);
                    }
                }
            }
        }
        out.append('"');
    }
}
