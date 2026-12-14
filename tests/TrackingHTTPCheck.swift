import Foundation

// xcrun swiftc -O Youshiki/Policy/YoushikiPolicy.swift Youshiki/Product/Tracking/YKTrackerProvider.swift Youshiki/Product/Tracking/YKTrackingModels.swift Youshiki/Product/Tracking/YKTrackingHTTP.swift tests/TrackingHTTPCheck.swift -o /tmp/tracking-http-check && /tmp/tracking-http-check
// Uses a real loopback HTTP server from the installed Python standard library. No account or owner data.
@main
struct TrackingHTTPCheck {
    static func main() async throws {
        let script = #"""
import http.server, sys
limit = int(sys.argv[1])
leaks = 0
class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args): pass
    def do_GET(self):
        global leaks
        if self.path == '/redirect':
            self.send_response(302)
            self.send_header('Location', 'http://localhost:%d/leak' % self.server.server_port)
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        if self.path == '/leak': leaks += 1
        if self.path == '/count': body = str(leaks).encode()
        elif self.path in ('/large', '/stream'): body = b'x' * (limit + 1)
        else:
            if self.headers.get('Authorization') != 'Bearer fixture':
                self.send_response(401)
                self.end_headers()
                return
            body = b'{"progress":12}'
        self.send_response(200)
        if self.path != '/stream': self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try: self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError): pass
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
print(server.server_port, flush=True)
server.serve_forever()
"""#
        let server = Process()
        let pipe = Pipe()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        server.arguments = ["python3", "-u", "-c", script, String(YoushikiPolicy.engineResponseLimitBytes)]
        server.standardOutput = pipe
        try server.run()
        defer { server.terminate(); server.waitUntilExit() }
        var line = Data()
        while true {
            let byte = pipe.fileHandleForReading.readData(ofLength: 1)
            guard !byte.isEmpty else { preconditionFailure("HTTP fixture stopped before readiness") }
            if byte == Data([10]) { break }
            line.append(byte)
        }
        let port = String(data: line, encoding: .utf8)!
        let base = URL(string: "http://127.0.0.1:\(port)")!
        let http = YKTrackerHTTP()
        let data = try await http.success(.kavita, base.appending(path: "json"), headers: ["Authorization": "Bearer fixture"])
        precondition(YKTrackerHTTP.parseJSONObject(data)?["progress"] as? Int == 12, "authenticated JSON reaches the tracker")
        let (_, status) = try await http.data(.kavita, base.appending(path: "redirect"), headers: ["Authorization": "Bearer fixture"])
        precondition(status == 302, "API redirect stays visible to the caller")
        let count = try await http.success(.kavita, base.appending(path: "count"))
        precondition(String(data: count, encoding: .utf8) == "0", "redirect never reaches another origin")
        for path in ["large", "stream"] {
            do {
                _ = try await http.data(.kavita, base.appending(path: path))
                preconditionFailure("oversized \(path) response entered tracking")
            } catch YKTrackingError.invalidResponse { }
        }
        print("PASS native tracker HTTP: real authenticated JSON, refused redirects, declared and streamed byte limits")
    }
}
