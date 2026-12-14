#!/usr/bin/env python3
"""Hacker News and the Safari Reading List as two EPUB books for Sticky OS.

  uv run --with pyserial scripts/sticky/reads.py      # build both, copy them to books/ over USB
  python3 scripts/sticky/reads.py --out DIR            # build only, into DIR

Sticky OS 1.8 has no plugins. Its Books app reads EPUB from books/ on the microSD card,
and the board's serial port takes `sdput <path> <offset> <base64>`. Books shows text only.
"""
import base64
import glob
import json
import os
import plistlib
import re
import sys
import tempfile
import time
import urllib.parse
import urllib.request
import uuid
import zipfile
from concurrent.futures import ThreadPoolExecutor
from html import unescape
from html.parser import HTMLParser
from xml.sax.saxutils import escape

STORIES, COMMENTS, MAX_TEXT = 30, 3, 50_000  # front page, top comments a story, characters an article
UA = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Safari/605.1.15"}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=15) as r:
        return r.read(5_000_000), r.headers.get_content_type(), r.headers.get_content_charset() or "utf-8"


def api(url):
    return json.loads(get(url)[0])


class Readable(HTMLParser):
    """Headings, paragraphs, list items, quotes and code, preferring <article>, then <main>."""
    SKIP = {"script", "style", "noscript", "svg", "nav", "header", "footer", "aside", "form", "button", "iframe"}
    BLOCK = {"p": "p", "li": "p", "h1": "h2", "h2": "h2", "h3": "h3", "h4": "h3", "blockquote": "blockquote", "pre": "pre"}

    def __init__(self):
        super().__init__()
        self.skip, self.tag, self.buf, self.blocks = 0, None, [], []
        self.inside = {"article": 0, "main": 0}

    def handle_starttag(self, tag, attrs):
        if tag in self.SKIP:
            self.skip += 1
        elif tag in self.inside:
            self.inside[tag] += 1
        elif tag in self.BLOCK and not self.skip and self.tag != "pre":
            self.flush()
            self.tag = self.BLOCK[tag]
        elif tag == "br":
            self.buf.append("\n")

    def handle_endtag(self, tag):
        if tag in self.SKIP:
            self.skip = max(0, self.skip - 1)
        elif tag in self.inside:
            self.inside[tag] = max(0, self.inside[tag] - 1)
        elif tag in self.BLOCK and (self.tag != "pre" or tag == "pre"):
            self.flush()

    def handle_data(self, data):
        if self.tag and not self.skip:
            self.buf.append(data)

    def flush(self):
        text = "".join(self.buf)
        text = text.strip("\n") if self.tag == "pre" else " ".join(text.split())
        if self.tag and len(text) > 1:
            self.blocks.append((self.tag, text, self.inside["article"] > 0, self.inside["main"] > 0))
        self.tag, self.buf = None, []

    def text(self):
        self.flush()
        for where in (2, 3):  # inside <article>, else inside <main>, else everything
            if any(b[where] for b in self.blocks):
                return cap([b[:2] for b in self.blocks if b[where]])
        return cap([b[:2] for b in self.blocks])


def cap(blocks):
    out, total = [], 0
    for tag, text in blocks:
        if total > MAX_TEXT:
            out.append(("p", "[The rest is cut. Open the link to read on.]"))
            break
        out.append((tag, text))
        total += len(text)
    return out


def article(url):
    """The page's readable blocks, or one line that says why there are none."""
    try:
        body, kind, charset = get(url)
    except Exception as error:  # a dead link or a block must not stop the book
        return [("p", f"[Could not load the page: {error}]")]
    if kind != "text/html":
        return [("p", f"[The link is {kind}, not a web page.]")]
    parser = Readable()
    parser.feed(body.decode(charset, "replace"))
    return parser.text() or [("p", "[The page has no readable text. It may need JavaScript.]")]


def hn_html(text):
    """Hacker News comment or post HTML as paragraphs."""
    return [("p", unescape(re.sub(r"<[^>]+>", "", p)).strip()) for p in (text or "").split("<p>") if p.strip()]


def item(id):
    """One Hacker News item, or None: a failed comment must not stop the book."""
    try:
        return api(f"https://hacker-news.firebaseio.com/v0/item/{id}.json")
    except Exception:
        return None


def story(hit):
    kids = (item(hit["objectID"]) or {}).get("kids", [])
    blocks = hn_html(hit.get("story_text")) + (article(hit["url"]) if hit.get("url") else [])
    comments = [item(kid) for kid in kids[:COMMENTS + 3]]
    comments = [c for c in comments if c and c.get("text") and not c.get("deleted") and not c.get("dead")][:COMMENTS]
    if comments:
        blocks.append(("h2", "Top comments"))
        for c in comments:
            blocks += [("h3", c.get("by", "?"))] + hn_html(c["text"])
    host = urllib.parse.urlparse(hit.get("url") or "").hostname or "news.ycombinator.com"
    meta = f"{hit.get('points', 0)} points, {hit.get('num_comments', 0)} comments, {host}"
    return hit["title"], meta, blocks


def reading_list():
    """Safari Reading List items as (title, url), newest first."""
    with open(os.path.expanduser("~/Library/Safari/Bookmarks.plist"), "rb") as f:
        root = plistlib.load(f)
    folder = next((c for c in root.get("Children", []) if c.get("Title") == "com.apple.ReadingList"), {})
    items = sorted(folder.get("Children", []), key=lambda i: i.get("ReadingList", {}).get("DateAdded", 0), reverse=True)
    return [(i.get("URIDictionary", {}).get("title") or i.get("URLString", ""), i.get("URLString", "")) for i in items]


def read(entry):
    title, url = entry
    return title, urllib.parse.urlparse(url).hostname or url, article(url)


def xhtml(title, meta, blocks):
    clean = lambda s: escape(re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", s))
    body = "".join(f"<{tag}>{clean(text)}</{tag}>" for tag, text in blocks)
    return ('<?xml version="1.0" encoding="utf-8"?>\n<html xmlns="http://www.w3.org/1999/xhtml">'
            f"<head><title>{clean(title)}</title></head><body><h1>{clean(title)}</h1>"
            f"<p><i>{clean(meta)}</i></p>{body}</body></html>")


def epub(path, title, author, chapters):
    """An EPUB 3 book with one chapter a story and a contents page."""
    uid = f"urn:uuid:{uuid.uuid4()}"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("mimetype", "application/epub+zip", compress_type=zipfile.ZIP_STORED)  # first and stored
        z.writestr("META-INF/container.xml",
                   '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                   '<rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>')
        items = "".join(f'<item id="c{i}" href="c{i}.xhtml" media-type="application/xhtml+xml"/>' for i in range(len(chapters)))
        spine = "".join(f'<itemref idref="c{i}"/>' for i in range(len(chapters)))
        z.writestr("book.opf",
                   '<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" '
                   f'unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">{uid}'
                   f"</dc:identifier><dc:title>{escape(title)}</dc:title><dc:creator>{escape(author)}</dc:creator>"
                   f'<dc:language>en</dc:language><meta property="dcterms:modified">{time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}'
                   '</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
                   f"{items}</manifest><spine>{spine}</spine></package>")
        toc = "".join(f'<li><a href="c{i}.xhtml">{escape(t)}</a></li>' for i, (t, _) in enumerate(chapters))
        z.writestr("nav.xhtml",
                   '<?xml version="1.0" encoding="utf-8"?><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
                   f'<head><title>{escape(title)}</title></head><body><nav epub:type="toc"><ol>{toc}</ol></nav></body></html>')
        for i, (_, page) in enumerate(chapters):
            z.writestr(f"c{i}.xhtml", page)


def lines(s, done, timeout):
    """Board lines until done(line) is true; [] after timeout."""
    end, buf, out = time.time() + timeout, b"", []
    while time.time() < end:
        buf += s.read(4096)
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            out.append(line.decode("utf-8", "replace").strip())
            if done(out[-1]):
                return out
    return []


def card_size(s, name):
    """The size of books/<name> on the card, as the board lists it."""
    s.write(b"sdls books\n")
    for line in lines(s, lambda l: l == "END", 10):
        if line.startswith("SDLS ") and line[5:].rsplit(" ", 1)[0] == name:
            return int(line.rsplit(" ", 1)[1])
    return 0


def push(paths):
    import serial  # pyserial: uv run --with pyserial

    ports = glob.glob("/dev/cu.usbmodem*")
    if not ports:
        sys.exit("No Sticky on USB. Plug it in, or use --out DIR.")
    s = serial.Serial()
    s.port, s.baudrate, s.timeout = ports[0], 115200, 0.2
    s.dtr = s.rts = False  # do not hold the chip in reset
    s.open()
    if lines(s, lambda l: l.startswith("sticky: starting"), 1.5):  # opening the port restarts this board
        lines(s, lambda l: l.startswith('@cfg {"ready"'), 30)
    for path in paths:
        data, name = open(path, "rb").read(), os.path.basename(path)
        off, misses = 0, 0
        while off < len(data):
            piece = base64.b64encode(data[off:off + 2048]).decode()
            s.write(f"sdput {urllib.parse.quote('books/' + name)} {off} {piece}\n".encode())
            answer = lines(s, lambda l: l.startswith("SDPUT "), 20)
            if answer and not answer[-1].endswith("failed"):
                off = int(answer[-1].rsplit(" ", 1)[1])
                continue
            # A busy board (WiFi, a screen refresh) can drop part of a line: go on from what reached the card.
            misses += 1
            if misses > 5:
                sys.exit(f"books/{name}: copy failed at byte {off}")
            time.sleep(2)
            off = card_size(s, name)
        print(f"books/{name}: {len(data)} bytes on the card")
    s.close()


def main():
    out = sys.argv[2] if sys.argv[1:2] == ["--out"] else tempfile.mkdtemp()
    os.makedirs(out, exist_ok=True)
    day = time.strftime("%a %d %b %Y")
    with ThreadPoolExecutor(12) as pool:
        hits = api(f"https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage={STORIES}")["hits"]
        stories = list(pool.map(story, hits))
        reads = list(pool.map(read, reading_list()))
    books = []
    for name, chapters in (("Hacker News", stories), ("Reading List", reads)):
        if chapters:
            books.append(os.path.join(out, f"{name}.epub"))
            epub(books[-1], name, day, [(t, xhtml(t, m, b)) for t, m, b in chapters])
            print(f"{books[-1]}: {len(chapters)} chapters, {os.path.getsize(books[-1])} bytes")
    if sys.argv[1:2] != ["--out"]:
        push(books)


if __name__ == "__main__":
    main()
