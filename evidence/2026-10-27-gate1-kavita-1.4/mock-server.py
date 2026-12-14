#!/usr/bin/env python3
"""Mock Kavita server for the desktop compat harness.

Serves one series, one chapter and a 1x1 PNG page. Public-domain test content only.
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PNG = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4"
    "890000000a49444154789c6300010000050001"
    "0d0a2db40000000049454e44ae426082"
)

SERIES = {
    "id": 1,
    "name": "Test Series",
    "originalName": "Test Series",
    "localizedName": "Test Series",
    "sortName": "test series",
    "libraryId": 1,
    "libraryName": "Manga",
    "created": "2020-01-01T00:00:00.00000000",
    "coverImageLocked": False,
    "format": 1,
    "pages": 1,
    "pagesRead": 0,
    "thumbnail_url": "/api/image/series-cover?seriesId=1",
    "userRating": 0.0,
    "userReview": None,
}

METADATA = {
    "id": 1,
    "seriesId": 1,
    "summary": "A public-domain test series.",
    "publicationStatus": 0,
    "ageRating": 0,
    "genres": [],
    "writers": [],
    "coverArtists": [],
}

CHAPTER = {
    "id": 1,
    "volumeId": 1,
    "title": "Chapter 1",
    "number": "1",
    "range": "1",
    "pages": 1,
    "pagesRead": 0,
    "isSpecial": False,
    "coverImageLocked": False,
    "created": "2020-01-01T00:00:00.00000000",
}

VOLUME = {
    "id": 1,
    "seriesId": 1,
    "name": "Volume 1",
    "number": 1,
    "pages": 1,
    "pagesRead": 0,
    "created": "2020-01-01T00:00:00.00000000",
    "lastModified": "2020-01-01T00:00:00.00000000",
    "chapters": [CHAPTER],
}

LIBRARIES = [
    {"id": 1, "name": "Manga", "type": 0, "folders": [], "lastScanned": "2020-01-01T00:00:00.00000000"}
]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("[mock] " + (fmt % args) + "\n")

    def _send(self, status, body, content_type="application/json"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _path(self):
        parsed = urlparse(self.path)
        return parsed.path.rstrip("/") or "/", parse_qs(parsed.query)

    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def do_POST(self):
        path, query = self._path()
        self._body()
        lower = path.lower()
        if lower == "/api/plugin/authenticate":
            self._send(200, {"apiKey": query.get("apiKey", [""])[0],
                             "token": "mock-token", "username": "mock"})
        elif lower == "/api/series/all-v2":
            self._send(200, [SERIES])
        elif lower == "/api/series/list":
            self._send(200, [SERIES])
        elif lower == "/api/series/recently-added-v2":
            self._send(200, [SERIES])
        elif lower == "/api/plugin/version":
            self._send(200, {"currentVersion": "0.7.0.0", "isDocker": False})
        elif lower == "/api/filter/decode":
            self._send(200, {"id": 0, "name": "", "statements": [], "combination": 0,
                             "sortOptions": {"sortField": 0, "isAscending": True},
                             "limitTo": 0})
        else:
            self._send(404, {"error": "no mock for " + path})

    def do_GET(self):
        path, query = self._path()
        lower = path.lower()
        if lower in ("/api/series/all-v2", "/api/series/list"):
            self._send(200, [SERIES])
        elif lower.startswith("/api/series/volumes"):
            self._send(200, [VOLUME])
        elif lower.startswith("/api/series/metadata"):
            self._send(200, METADATA)
        elif lower.startswith("/api/series/") and lower.count("/") == 3:
            self._send(200, SERIES)
        elif lower.startswith("/api/reader/image"):
            self._send(200, PNG, "image/png")
        elif lower.startswith("/api/image/series-cover"):
            self._send(200, PNG, "image/png")
        elif lower == "/api/library" or lower.startswith("/api/library/"):
            self._send(200, LIBRARIES)
        elif lower.startswith("/api/plugin/version"):
            self._send(200, {"currentVersion": "0.7.0.0", "isDocker": False})
        elif lower in ("/api/metadata/tags", "/api/metadata/age-ratings",
                       "/api/metadata/languages", "/api/metadata/publication-status",
                       "/api/collection", "/api/readinglist", "/api/metadata/genres"):
            self._send(200, [])
        elif lower == "/api/health":
            self._send(200, {"status": "ok"})
        else:
            self._send(404, {"error": "no mock for " + path})


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
    ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
