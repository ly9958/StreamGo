import Foundation
import Network
import UniformTypeIdentifiers

/// WiFi file transfer service with embedded HTTP server.
/// Supports drag-and-drop via iTunes/Finder file sharing,
/// and a built-in web-based upload interface over local WiFi.
/// Permanently unlocked — no IAP gate.
final class FileTransferService: NSObject, ObservableObject {

    static let shared = FileTransferService()

    @Published var isServerRunning: Bool = false
    @Published var serverURL: String = ""
    @Published var transferLog: [String] = []
    @Published var localFiles: [FileItem] = []

    private var listener: NWListener?
    private var connectedClients: [NWConnection] = []

    private let serverPort: UInt16 = 8080
    private let documentsURL: URL

    private override init() {
        documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        super.init()
        refreshLocalFiles()
    }

    // MARK: - HTTP Server

    func startServer() {
        guard !isServerRunning else { return }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true

        do {
            listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: serverPort)!)
        } catch {
            log("Failed to start server: \(error.localizedDescription)")
            return
        }

        listener?.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    self?.isServerRunning = true
                    if let port = self?.listener?.port?.rawValue {
                        let ip = self?.getWiFiAddress() ?? "127.0.0.1"
                        self?.serverURL = "http://\(ip):\(port)"
                        self?.log("Server running at \(self?.serverURL ?? "")")
                    }
                case .failed(let error):
                    self?.log("Server error: \(error)")
                    self?.stopServer()
                default:
                    break
                }
            }
        }

        listener?.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }

        listener?.start(queue: .global(qos: .background))
    }

    func stopServer() {
        listener?.cancel()
        listener = nil
        connectedClients.forEach { $0.cancel() }
        connectedClients.removeAll()
        isServerRunning = false
        serverURL = ""
        log("Server stopped")
    }

    private func handleConnection(_ connection: NWConnection) {
        connectedClients.append(connection)
        connection.start(queue: .global(qos: .background))

        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, error in
            guard let data = data, let request = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            self?.processHTTPRequest(request, connection: connection)
        }
    }

    private func processHTTPRequest(_ raw: String, connection: NWConnection) {
        let lines = raw.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else { return }
        let parts = firstLine.components(separatedBy: " ")

        let method = parts.first ?? "GET"
        let path = parts.count > 1 ? parts[1] : "/"

        // Find Content-Length for file uploads
        var contentLength = 0
        var isMultipart = false
        var boundary: String?
        for line in lines {
            if line.lowercased().hasPrefix("content-length:") {
                contentLength = Int(line.components(separatedBy: ": ").last ?? "0") ?? 0
            }
            if line.lowercased().hasPrefix("content-type: multipart/form-data") {
                isMultipart = true
                if let bound = line.components(separatedBy: "boundary=").last {
                    boundary = bound
                }
            }
        }

        if method == "GET" && path == "/" {
            serveUploadPage(to: connection)
        } else if method == "POST" && path == "/upload" && isMultipart {
            receiveMultipartUpload(connection: connection, contentLength: contentLength, boundary: boundary)
        } else if method == "GET" && path.hasPrefix("/download/") {
            let filename = String(path.dropFirst("/download/".count))
            serveFile(filename, to: connection)
        } else {
            sendResponse(status: "404 Not Found", body: "Not Found", to: connection)
        }
    }

    // MARK: - HTTP Responses

    private func serveUploadPage(to connection: NWConnection) {
        let files = (try? FileManager.default.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: nil)) ?? []
        var fileListHTML = ""
        for file in files {
            let name = file.lastPathComponent
            fileListHTML += """
            <li><a href="/download/\(name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name)">\(name)</a></li>
            """
        }

        let html = """
        <!DOCTYPE html>
        <html lang="zh">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>StreamGo - WiFi 传文件</title>
            <style>
                * { box-sizing: border-box; margin: 0; padding: 0; }
                body { font-family: -apple-system, sans-serif; background: #0d0d1a; color: #e0e0e0; padding: 24px; min-height: 100vh; }
                .container { max-width: 480px; margin: 0 auto; }
                h1 { font-size: 24px; text-align: center; margin-bottom: 8px; background: linear-gradient(135deg, #7c3aed, #3b82f6); -webkit-background-clip: text; -webkit-text-fill-color: transparent; }
                .subtitle { text-align: center; color: #888; font-size: 13px; margin-bottom: 32px; }
                .upload-area { border: 2px dashed #7c3aed; border-radius: 16px; padding: 48px 24px; text-align: center; cursor: pointer; transition: all .2s; margin-bottom: 32px; }
                .upload-area:hover { border-color: #a78bfa; background: rgba(124,58,237,.08); }
                .upload-area input { display: none; }
                .upload-icon { font-size: 48px; margin-bottom: 12px; }
                .files-section h2 { font-size: 16px; margin-bottom: 12px; color: #a78bfa; }
                .files-section ul { list-style: none; }
                .files-section li { padding: 10px 14px; background: rgba(255,255,255,.04); border-radius: 8px; margin-bottom: 6px; font-size: 14px; }
                .files-section a { color: #93c5fd; text-decoration: none; }
                #status { text-align: center; font-size: 13px; color: #a78bfa; margin-top: 16px; min-height: 20px; }
                .footer { text-align: center; font-size: 11px; color: #555; margin-top: 48px; }
            </style>
        </head>
        <body>
            <div class="container">
                <h1>StreamGo</h1>
                <p class="subtitle">WiFi 无线传输 — 在同一网络下上传视频文件</p>
                <div class="upload-area" id="dropZone">
                    <div class="upload-icon">⬆️</div>
                    <p>点击选择文件 或 拖拽到此处</p>
                    <input type="file" id="fileInput" multiple accept="video/*">
                </div>
                <div class="files-section">
                    <h2>已上传文件</h2>
                    <ul>\(fileListHTML.isEmpty ? "<li style='color:#555;'>暂无文件</li>" : fileListHTML)</ul>
                </div>
                <p id="status"></p>
                <p class="footer">请确保 iPhone 与电脑在同一 WiFi 网络</p>
            </div>
            <script>
                const dropZone = document.getElementById('dropZone');
                const fileInput = document.getElementById('fileInput');
                const statusEl = document.getElementById('status');
                dropZone.addEventListener('click', () => fileInput.click());
                dropZone.addEventListener('dragover', e => { e.preventDefault(); dropZone.style.borderColor = '#a78bfa'; });
                dropZone.addEventListener('dragleave', () => dropZone.style.borderColor = '#7c3aed');
                dropZone.addEventListener('drop', e => {
                    e.preventDefault();
                    dropZone.style.borderColor = '#7c3aed';
                    uploadFiles(e.dataTransfer.files);
                });
                fileInput.addEventListener('change', e => uploadFiles(e.target.files));
                async function uploadFiles(files) {
                    for (const file of files) {
                        statusEl.textContent = '正在上传: ' + file.name + '...';
                        const formData = new FormData();
                        formData.append('file', file);
                        try {
                            const res = await fetch('/upload', { method: 'POST', body: formData });
                            const text = await res.text();
                            statusEl.textContent = text;
                            if (res.ok) setTimeout(() => location.reload(), 1000);
                        } catch(e) {
                            statusEl.textContent = '上传失败: ' + e.message;
                        }
                    }
                }
            </script>
        </body>
        </html>
        """
        sendResponse(status: "200 OK", contentType: "text/html; charset=utf-8", body: html, to: connection)
    }

    private func serveFile(_ filename: String, to connection: NWConnection) {
        let fileURL = documentsURL.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: fileURL) else {
            sendResponse(status: "404 Not Found", body: "File not found", to: connection)
            return
        }
        sendBinaryResponse(data: data, filename: filename, to: connection)
    }

    private func receiveMultipartUpload(connection: NWConnection, contentLength: Int, boundary: String?) {
        guard let boundary = boundary else {
            sendResponse(status: "400 Bad Request", body: "Missing boundary", to: connection)
            return
        }

        connection.receive(minimumIncompleteLength: contentLength, maximumLength: contentLength + 1024) { [weak self] data, _, _, error in
            guard let data = data else {
                self?.sendResponse(status: "500 Internal Server Error", body: "No data received", to: connection)
                return
            }
            self?.parseMultipart(data: data, boundary: boundary, connection: connection)
        }
    }

    private func parseMultipart(data: Data, boundary: String, connection: NWConnection) {
        let boundaryData = Data("--\(boundary)".utf8)
        let endBoundaryData = Data("--\(boundary)--".utf8)

        guard let range = data.range(of: boundaryData) else {
            sendResponse(status: "400 Bad Request", body: "Invalid multipart data", to: connection)
            return
        }

        // Find the part after the first boundary
        var start = range.upperBound
        // Skip \r\n after boundary
        if start + 2 <= data.count { start += 2 }

        // Find headers end (\r\n\r\n)
        guard let headerEndRange = data[start...].range(of: Data("\r\n\r\n".utf8)) else {
            sendResponse(status: "400 Bad Request", body: "No headers found", to: connection)
            return
        }

        let bodyStart = start + headerEndRange.upperBound

        // Find end boundary
        guard let endRange = data[bodyStart...].range(of: endBoundaryData) else {
            sendResponse(status: "400 Bad Request", body: "No end boundary", to: connection)
            return
        }

        var fileData = data.subdata(in: bodyStart..<(bodyStart + endRange.lowerBound))
        // Trim trailing \r\n before boundary
        if fileData.count >= 2, fileData.suffix(2) == Data("\r\n".utf8) {
            fileData = fileData.dropLast(2)
        }

        // Extract filename from headers
        let headersData = data[start..<(start + headerEndRange.lowerBound)]
        let headersString = String(data: headersData, encoding: .utf8) ?? ""
        var filename = "upload_\(Int(Date().timeIntervalSince1970)).mp4"
        if let nameRange = headersString.range(of: "filename=\""),
           let endQuote = headersString[nameRange.upperBound...].range(of: "\"") {
            filename = String(headersString[nameRange.upperBound..<endQuote.lowerBound])
        }

        let fileURL = documentsURL.appendingPathComponent(filename)
        do {
            try fileData.write(to: fileURL)
            log("Uploaded: \(filename) (\(ByteCountFormatter.string(fromByteCount: Int64(fileData.count), countStyle: .file)))")
            refreshLocalFiles()
            sendResponse(status: "200 OK", body: "上传成功: \(filename)", to: connection)
        } catch {
            sendResponse(status: "500 Internal Server Error", body: "Save failed: \(error.localizedDescription)", to: connection)
        }
    }

    // MARK: - Response Helpers

    private func sendResponse(status: String, contentType: String = "text/plain; charset=utf-8", body: String, to connection: NWConnection) {
        let data = body.data(using: .utf8)!
        sendResponse(status: status, contentType: contentType, data: data, to: connection)
    }

    private func sendResponse(status: String, contentType: String = "text/plain; charset=utf-8", data: Data, to connection: NWConnection) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(data.count)\r\n"
        header += "Connection: close\r\n"
        header += "\r\n"

        var response = header.data(using: .utf8)!
        response.append(data)
        connection.send(content: response, completion: .contentProcessed({ _ in
            connection.cancel()
        }))
    }

    private func sendBinaryResponse(data: Data, filename: String, to connection: NWConnection) {
        var header = "HTTP/1.1 200 OK\r\n"
        header += "Content-Type: application/octet-stream\r\n"
        header += "Content-Disposition: attachment; filename=\"\(filename)\"\r\n"
        header += "Content-Length: \(data.count)\r\n"
        header += "Connection: close\r\n"
        header += "\r\n"

        var response = header.data(using: .utf8)!
        response.append(data)
        connection.send(content: response, completion: .contentProcessed({ _ in
            connection.cancel()
        }))
    }

    // MARK: - Local File Management

    func refreshLocalFiles() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            localFiles = []
            return
        }
        localFiles = files
            .filter { $0.pathExtension.lowercased() != "" }
            .compactMap { url in
                let resource = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                return FileItem(
                    url: url,
                    name: url.lastPathComponent,
                    size: Int64(resource?.fileSize ?? 0),
                    modificationDate: resource?.contentModificationDate
                )
            }
            .sorted { ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast) }
    }

    func deleteFile(_ item: FileItem) {
        try? FileManager.default.removeItem(at: item.url)
        refreshLocalFiles()
    }

    func shareFile(_ item: FileItem) -> URL {
        item.url
    }

    // MARK: - Helpers

    private func getWiFiAddress() -> String? {
        var addr: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            let addrFamily = ptr.pointee.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET), (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0 {
                let name = String(cString: ptr.pointee.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(ptr.pointee.ifa_addr, socklen_t(ptr.pointee.ifa_addr.pointee.sa_len),
                                   &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        addr = String(cString: hostname)
                    }
                }
            }
        }
        return addr
    }

    private func log(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.transferLog.append("[\(Date().formatted(date: .omitted, time: .shortened))] \(message)")
        }
    }
}

// MARK: - File Item

struct FileItem: Identifiable, Hashable {
    let id: UUID = UUID()
    let url: URL
    let name: String
    let size: Int64
    let modificationDate: Date?

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
