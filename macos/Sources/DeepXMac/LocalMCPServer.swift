import Foundation
import Darwin

final class LocalMCPServer {
    private let port: UInt16 = 8789
    private let queue = DispatchQueue(label: "ai.skydive.deepx.mcp.accept")
    private var listener: Int32 = -1
    private var running = false
    private var token = ""
    private let handler: (String, [String: Any]) -> String

    init(handler: @escaping (String, [String: Any]) -> String) { self.handler = handler }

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

    func stop() {
        running = false
        if listener >= 0 { Darwin.shutdown(listener, SHUT_RDWR); Darwin.close(listener); listener = -1 }
    }

    private func acceptLoop() {
        while running {
            let client = Darwin.accept(listener, nil, nil)
            if client < 0 { if !running { break }; continue }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.serve(client) }
        }
    }

    private func serve(_ fd: Int32) {
        defer { Darwin.shutdown(fd, SHUT_RDWR); Darwin.close(fd) }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        var headerEnd: Range<Data.Index>?
        while data.count < 1_100_000 && headerEnd == nil {
            let n = buffer.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
            if n <= 0 { return }
            data.append(contentsOf: buffer.prefix(n))
            headerEnd = data.range(of: Data([13,10,13,10]))
        }
        guard let split = headerEnd,
              let header = String(data: data[..<split.lowerBound], encoding: .utf8) else { return }
        let lines = header.components(separatedBy: "\r\n")
        let first = lines.first?.split(separator: " ") ?? []
        guard first.count >= 2, first[0] == "POST", first[1] == "/mcp" else {
            respond(fd, status: 404, body: ["error": "POST /mcp only"]); return
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1).map(String.init)
            if pair.count == 2 { headers[pair[0].trimmingCharacters(in: .whitespaces).lowercased()] = pair[1].trimmingCharacters(in: .whitespaces) }
        }
        guard headers["authorization"] == "Bearer \(token)" else {
            respond(fd, status: 401, body: ["error": "Unauthorized"]); return
        }
        let contentLength = min(Int(headers["content-length"] ?? "0") ?? 0, 1_000_000)
        let bodyStart = split.upperBound
        while data.count - bodyStart < contentLength {
            let n = Darwin.recv(fd, &buffer, buffer.count, 0)
            if n <= 0 { return }
            data.append(buffer, count: n)
        }
        let bodyData = data.subdata(in: bodyStart..<(bodyStart + contentLength))
        guard let request = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              let method = request["method"] as? String else {
            respond(fd, status: 400, body: ["error": "Invalid JSON-RPC request"]); return
        }
        let id = request["id"] ?? NSNull()
        let params = request["params"] as? [String: Any] ?? [:]
        if method.hasPrefix("notifications/") { respond(fd, status: 202, body: [:]); return }
        var result: [String: Any]
        switch method {
        case "initialize":
            result = ["protocolVersion": "2025-06-18", "capabilities": ["tools": ["listChanged": false]], "serverInfo": ["name": "deepx-jarvis-macos", "version": "0.2.0"]]
        case "ping":
            result = [:]
        case "tools/list":
            let tools: [[String: Any]] = [
                ["name":"get_status","description":"Read assistant status.","inputSchema":["type":"object","properties":[:]]],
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
            respond(fd, status: 200, body: ["jsonrpc":"2.0","id":id,"error":["code":-32601,"message":"Method not found"]]); return
        }
        respond(fd, status: 200, body: ["jsonrpc":"2.0","id":id,"result":result])
    }

    private func respond(_ fd: Int32, status: Int, body: [String: Any]) {
        let payload = (try? JSONSerialization.data(withJSONObject: body, options: [.fragmentsAllowed])) ?? Data("{}".utf8)
        let label = status == 200 ? "OK" : status == 202 ? "Accepted" : status == 401 ? "Unauthorized" : status == 404 ? "Not Found" : "Bad Request"
        let header = "HTTP/1.1 \(status) \(label)\r\nContent-Type: application/json\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        _ = header.withCString { Darwin.send(fd, $0, strlen($0), 0) }
        payload.withUnsafeBytes { raw in if let base = raw.baseAddress { _ = Darwin.send(fd, base, raw.count, 0) } }
    }

    private func error(_ text: String) -> NSError {
        NSError(domain: "DeepXMCP", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }
}
