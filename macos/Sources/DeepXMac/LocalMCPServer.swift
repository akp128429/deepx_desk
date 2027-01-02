import Foundation
import Darwin

final class LocalMCPServer {
    private let port: UInt16 = 8789
    private let queue = DispatchQueue(label: "ai.skydive.deepx.mcp.accept")
    private let clients = OperationQueue()
    private var listener: Int32 = -1
    private var running = false
    private var token = ""
    private let tokenLock = NSLock()
    private let handler: (String, [String: Any]) -> String
    private let maxHeaderBytes = 16 * 1024
    private let maxBodyBytes = 256 * 1024

    init(handler: @escaping (String, [String: Any]) -> String) {
        self.handler = handler
        clients.name = "ai.skydive.deepx.mcp.clients"
        clients.maxConcurrentOperationCount = 4
        clients.qualityOfService = .userInitiated
    }

    func start() throws -> String {
        if running { return token }
        token = KeychainStore.get("mcp.bearer.token") ?? UUID().uuidString.replacingOccurrences(of: "-", with: "") + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        KeychainStore.set(token, for: "mcp.bearer.token")
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw error("Could not create MCP socket.") }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        inet_pton(AF_INET, "127.0.0.1", &address.sin_addr)
        let bindResult = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bindResult == 0, Darwin.listen(fd, 16) == 0 else {
            Darwin.close(fd)
            throw error("Could not bind MCP to 127.0.0.1:8789. Check whether the port is already in use.")
        }
        listener = fd
        running = true
        queue.async { [weak self] in self?.acceptLoop() }
        return token
    }

    func rotateToken() -> String {
        let fresh = UUID().uuidString.replacingOccurrences(of: "-", with: "") + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        tokenLock.lock(); token = fresh; tokenLock.unlock()
        KeychainStore.set(fresh, for: "mcp.bearer.token")
        return fresh
    }

    func stop() {
        running = false
        if listener >= 0 {
            Darwin.shutdown(listener, SHUT_RDWR)
            Darwin.close(listener)
            listener = -1
        }
        clients.cancelAllOperations()
    }

    private func acceptLoop() {
        while running {
            let client = Darwin.accept(listener, nil, nil)
            if client < 0 {
                if !running { break }
                continue
            }
            clients.addOperation { [weak self] in self?.serve(client) }
        }
    }

    private func serve(_ fd: Int32) {
        defer { Darwin.shutdown(fd, SHUT_RDWR); Darwin.close(fd) }
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        var headerEnd: Range<Data.Index>?
        while data.count <= maxHeaderBytes && headerEnd == nil {
            let n = buffer.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
            if n <= 0 { return }
            data.append(contentsOf: buffer.prefix(n))
            headerEnd = data.range(of: Data([13, 10, 13, 10]))
        }
        guard let split = headerEnd, split.lowerBound <= maxHeaderBytes,
              let header = String(data: data[..<split.lowerBound], encoding: .utf8) else {
            respond(fd, status: 413, body: ["error": "HTTP headers too large or malformed"])
            return
        }

        let lines = header.components(separatedBy: "\r\n")
        let first = lines.first?.split(separator: " ") ?? []
        guard first.count == 3, first[0] == "POST", first[1] == "/mcp", first[2].hasPrefix("HTTP/1.") else {
            respond(fd, status: 404, body: ["error": "POST /mcp only"])
            return
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1).map(String.init)
            if pair.count == 2 {
                headers[pair[0].trimmingCharacters(in: .whitespaces).lowercased()] = pair[1].trimmingCharacters(in: .whitespaces)
            }
        }
        if let origin = headers["origin"], let host = URLComponents(string: origin)?.host?.lowercased(),
           !["localhost", "127.0.0.1", "::1"].contains(host) {
            respond(fd, status: 403, body: ["error": "MCP accepts browser origins from localhost only"])
            return
        }

        let supportedVersions: Set<String> = ["2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
        if let version = headers["mcp-protocol-version"], !supportedVersions.contains(version) {
            respond(fd, status: 400, body: ["jsonrpc": "2.0", "id": NSNull(),
                "error": ["code": -32602, "message": "Unsupported MCP protocol version.",
                          "data": ["supportedVersions": Array(supportedVersions).sorted().reversed()] ]])
            return
        }

        tokenLock.lock(); let expectedAuthorization = "Bearer " + token; tokenLock.unlock()
        guard headers["authorization"] == expectedAuthorization else {
            respond(fd, status: 401, body: ["error": "Unauthorized"])
            return
        }
        guard headers["transfer-encoding"] == nil else {
            respond(fd, status: 400, body: ["error": "Transfer-Encoding is not supported"])
            return
        }
        guard let contentType = headers["content-type"]?.lowercased(),
              contentType.contains("application/json") else {
            respond(fd, status: 415, body: ["error": "Content-Type must be application/json"])
            return
        }
        guard let rawLength = headers["content-length"], let contentLength = Int(rawLength),
              contentLength > 0, contentLength <= maxBodyBytes else {
            respond(fd, status: 413, body: ["error": "Content-Length must be between 1 and 262144 bytes"])
            return
        }

        let bodyStart = split.upperBound
        while data.count - bodyStart < contentLength {
            let n = buffer.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
            if n <= 0 { return }
            data.append(contentsOf: buffer.prefix(n))
            if data.count - bodyStart > maxBodyBytes { return }
        }
        let bodyData = data.subdata(in: bodyStart..<(bodyStart + contentLength))
        guard let request = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              request["jsonrpc"] as? String == "2.0",
              let method = request["method"] as? String, !method.isEmpty else {
            respond(fd, status: 400, body: ["error": "Invalid JSON-RPC 2.0 request"])
            return
        }
        let id = request["id"] ?? NSNull()
        let params = request["params"] as? [String: Any] ?? [:]
        let requestMeta = params["_meta"] as? [String: Any] ?? [:]
        let bodyProtocolVersion = requestMeta["io.modelcontextprotocol/protocolVersion"] as? String
        let headerProtocolVersion = headers["mcp-protocol-version"]
        if bodyProtocolVersion == "2026-07-28" || headerProtocolVersion == "2026-07-28" {
            guard bodyProtocolVersion == "2026-07-28", headerProtocolVersion == "2026-07-28",
                  headers["mcp-method"] == method else {
                respond(fd, status: 400, body: ["jsonrpc": "2.0", "id": id,
                    "error": ["code": -32600, "message": "MCP protocol version metadata or Mcp-Method header is missing or mismatched."]])
                return
            }
            if method == "tools/call" {
                let requestedTool = (params["name"] as? String) ?? ""
                guard !requestedTool.isEmpty, headers["mcp-name"] == requestedTool else {
                    respond(fd, status: 400, body: ["jsonrpc": "2.0", "id": id,
                        "error": ["code": -32600, "message": "Mcp-Name header must match params.name for tools/call."]])
                    return
                }
            }
        }
        if method.hasPrefix("notifications/") {
            // JSON-RPC notifications have no id and MUST NOT receive a JSON-RPC
            // response body. HTTP 202 with an empty body is the MCP transport ack.
            respond(fd, status: 202, body: nil)
            return
        }
        guard request["id"] != nil else {
            respond(fd, status: 400, body: ["jsonrpc": "2.0", "id": NSNull(),
                "error": ["code": -32600, "message": "A JSON-RPC request must include an id."]])
            return
        }

        var result: [String: Any]
        switch method {
        case "server/discover":
            result = [
                "resultType": "complete",
                "supportedVersions": ["2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"],
                "capabilities": ["tools": ["listChanged": false]],
                "_meta": ["io.modelcontextprotocol/serverInfo": ["name": "deepx-jarvis-macos", "version": "0.5.0"]],
                "instructions": "DeepX Jarvis exposes local screen, browser, accessibility, file and approval-gated desktop automation tools. Consequential actions require explicit user approval in the app or by voice.",
                "ttlMs": 300000,
                "cacheScope": "private"
            ]
        case "initialize":
            let supportedVersions: Set<String> = ["2026-07-28", "2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            guard let requested = params["protocolVersion"] as? String else {
                respond(fd, status: 200, body: ["jsonrpc": "2.0", "id": id,
                    "error": ["code": -32602, "message": "initialize requires protocolVersion."]])
                return
            }
            guard supportedVersions.contains(requested) else {
                respond(fd, status: 200, body: ["jsonrpc": "2.0", "id": id,
                    "error": ["code": -32602, "message": "Unsupported MCP protocol version. Supported: 2025-06-18, 2025-03-26, 2024-11-05."]])
                return
            }
            result = [
                "protocolVersion": requested,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "deepx-jarvis-macos", "version": "0.4.0"]
            ]
        case "ping":
            result = [:]
        case "tools/list":
            let tools: [[String: Any]] = [
                ["name":"get_status","description":"Read assistant status.","inputSchema":["type":"object","properties":[:]]],
                ["name":"inspect_browser_page","description":"Inspect the active Safari or Chrome tab title and URL; macOS may request Automation permission.","inputSchema":["type":"object","properties":[:]]],
                ["name":"extract_browser_page","description":"Read up to 12,000 characters of visible text from the active Safari or Chrome tab.","inputSchema":["type":"object","properties":[:]]],
                ["name":"list_browser_tabs","description":"List open Safari or Chrome tabs with window and tab indexes.","inputSchema":["type":"object","properties":[:]]],
                ["name":"inspect_browser_forms","description":"Inspect form controls in the active browser tab; password and file values are never exposed.","inputSchema":["type":"object","properties":[:]]],
                ["name":"prepare_select_browser_tab","description":"Prepare selecting a browser window/tab by 1-based indexes. Requires user approval.","inputSchema":["type":"object","properties":["window_index":["type":"integer"],"tab_index":["type":"integer"]],"required":["window_index","tab_index"]]],
                ["name":"prepare_fill_browser_form","description":"Prepare filling browser form controls using CSS selectors. Restricted fields are blocked. Requires user approval.","inputSchema":["type":"object","properties":["fields":["type":"object"]],"required":["fields"]]],
                ["name":"prepare_submit_browser_form","description":"Prepare submitting a form selected by CSS selector. Requires user approval.","inputSchema":["type":"object","properties":["selector":["type":"string"]],"required":["selector"]]],
                ["name":"prepare_open_url","description":"Prepare opening a validated http/https URL in the default browser. Requires user approval.","inputSchema":["type":"object","properties":["url":["type":"string"]],"required":["url"]]],
                ["name":"cancel_pending_action","description":"Cancel the currently pending approval. No desktop action will execute.","inputSchema":["type":"object","properties":[:]]],
                ["name":"read_screen","description":"Capture and OCR the visible Mac screen on request.","inputSchema":["type":"object","properties":[:]]],
                ["name":"list_directory","description":"List a local directory, skipping hidden files.","inputSchema":["type":"object","properties":["path":["type":"string"]],"required":["path"]]],
                ["name":"read_text_file","description":"Read UTF-8 text up to 1 MB, excluding credential locations.","inputSchema":["type":"object","properties":["path":["type":"string"]],"required":["path"]]],
                ["name":"inspect_focus","description":"Read the focused macOS accessibility element.","inputSchema":["type":"object","properties":[:]]],
                ["name":"inspect_accessibility_tree","description":"Read a bounded accessibility tree for the frontmost Mac application.","inputSchema":["type":"object","properties":[:]]],
                ["name":"prepare_press_element","description":"Prepare pressing a frontmost app accessibility element by exact label. Requires user approval.","inputSchema":["type":"object","properties":["target":["type":"string"]],"required":["target"]]],
                ["name":"prepare_set_value","description":"Prepare setting a frontmost app accessibility field by exact label. Requires user approval.","inputSchema":["type":"object","properties":["target":["type":"string"],"value":["type":"string"]],"required":["target","value"]]],
                ["name":"prepare_open_path","description":"Prepare opening a local file or folder. Requires user approval.","inputSchema":["type":"object","properties":["path":["type":"string"]],"required":["path"]]],
                ["name":"prepare_create_folder","description":"Prepare creating a local folder. Requires user approval.","inputSchema":["type":"object","properties":["path":["type":"string"]],"required":["path"]]],
                ["name":"prepare_copy_item","description":"Prepare copying a local file or folder without overwriting. Requires user approval.","inputSchema":["type":"object","properties":["source":["type":"string"],"destination":["type":"string"]],"required":["source","destination"]]],
                ["name":"prepare_move_item","description":"Prepare moving a local file or folder without overwriting. Requires user approval.","inputSchema":["type":"object","properties":["source":["type":"string"],"destination":["type":"string"]],"required":["source","destination"]]],
                ["name":"prepare_trash_item","description":"Prepare moving a local file or folder to macOS Trash. Requires user approval.","inputSchema":["type":"object","properties":["path":["type":"string"]],"required":["path"]]],
                ["name":"prepare_open_app","description":"Prepare opening an installed Mac app. User must approve in DeepX Jarvis.","inputSchema":["type":"object","properties":["name":["type":"string"]],"required":["name"]]],
                ["name":"prepare_click","description":"Prepare a mouse click. User must approve in DeepX Jarvis.","inputSchema":["type":"object","properties":["x":["type":"number"],"y":["type":"number"]],"required":["x","y"]]],
                ["name":"prepare_right_click","description":"Prepare a right click. Requires user approval.","inputSchema":["type":"object","properties":["x":["type":"number"],"y":["type":"number"]],"required":["x","y"]]],
                ["name":"prepare_double_click","description":"Prepare a double click. Requires user approval.","inputSchema":["type":"object","properties":["x":["type":"number"],"y":["type":"number"]],"required":["x","y"]]],
                ["name":"prepare_drag","description":"Prepare a drag from start to end coordinates. Requires user approval.","inputSchema":["type":"object","properties":["x1":["type":"number"],"y1":["type":"number"],"x2":["type":"number"],"y2":["type":"number"]],"required":["x1","y1","x2","y2"]]],
                ["name":"prepare_scroll","description":"Prepare vertical scrolling. User must approve in DeepX Jarvis.","inputSchema":["type":"object","properties":["delta_y":["type":"integer"]],"required":["delta_y"]]],
                ["name":"prepare_key","description":"Prepare a supported key press or safe command shortcut. User must approve in DeepX Jarvis.","inputSchema":["type":"object","properties":["key":["type":"string"]],"required":["key"]]],
                ["name":"prepare_type_text","description":"Prepare text entry. User must approve in DeepX Jarvis.","inputSchema":["type":"object","properties":["text":["type":"string"]],"required":["text"]]]
            ]
            result = ["tools": tools]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let output = handler(name, args)
            result = ["content": [["type":"text","text":output]], "isError": output.hasPrefix("ERROR:")]
        default:
            respond(fd, status: 200, body: ["jsonrpc":"2.0","id":id,"error":["code":-32601,"message":"Method not found"]])
            return
        }
        respond(fd, status: 200, body: ["jsonrpc":"2.0","id":id,"result":result])
    }

    private func respond(_ fd: Int32, status: Int, body: [String: Any]?) {
        let payload = body.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed]) } ?? Data()
        let label = status == 200 ? "OK" : status == 202 ? "Accepted" : status == 401 ? "Unauthorized" : status == 403 ? "Forbidden" : status == 404 ? "Not Found" : status == 413 ? "Payload Too Large" : status == 415 ? "Unsupported Media Type" : "Bad Request"
        let contentTypeHeader = body == nil ? "" : "Content-Type: application/json\r\n"
        let header = "HTTP/1.1 \(status) \(label)\r\n\(contentTypeHeader)Content-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(payload)
        response.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < raw.count {
                let n = Darwin.send(fd, base.advanced(by: sent), raw.count - sent, 0)
                if n <= 0 { break }
                sent += n
            }
        }
    }

    private func error(_ text: String) -> NSError {
        NSError(domain: "DeepXMCP", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }
}
