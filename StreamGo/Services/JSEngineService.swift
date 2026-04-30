import JavaScriptCore
import Foundation

/// Built-in JavaScript scripting engine using JavaScriptCore.
/// Users can write/import JS scripts to extend player functionality
/// (e.g., custom website video-source extraction, format conversion helpers).
/// Permanently unlocked — no IAP gate.
final class JSEngineService: NSObject, ObservableObject {

    static let shared = JSEngineService()

    @Published var scripts: [JSScript] = []
    @Published var consoleOutput: String = ""
    @Published var isExecuting: Bool = false

    private var context: JSContext!
    private let scriptsDirectory: URL

    private override init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        scriptsDirectory = docs.appendingPathComponent("StreamGo_Scripts", isDirectory: true)
        try? FileManager.default.createDirectory(at: scriptsDirectory, withIntermediateDirectories: true)
        super.init()
        setupJSContext()
        loadSavedScripts()
    }

    // MARK: - Context Setup

    private func setupJSContext() {
        context = JSContext()
        context.name = "StreamGo"

        // Exception handler
        context.exceptionHandler = { [weak self] ctx, exception in
            let msg = exception?.toString() ?? "Unknown JS error"
            DispatchQueue.main.async {
                self?.consoleOutput += "\n[Error] \(msg)"
            }
        }

        // ── Native Bridge: expose Swift APIs to JS ──

        // Console bridge
        let console = JSValue(newObjectIn: context)
        console?.setValue({ (message: String) in
            DispatchQueue.main.async { [weak self] in
                self?.consoleOutput += "\n\(message)"
            }
        } as @convention(block) (String) -> Void, forProperty: "log")
        context.setObject(console, forKeyedSubscript: "console" as NSString)

        // HTTP fetch bridge (for extracting video URLs from web pages)
        let fetch: @convention(block) (String, JSValue) -> Void = { [weak self] url, callback in
            guard let requestURL = URL(string: url) else {
                callback.call(withArguments: ["Error: Invalid URL", NSNull()])
                return
            }
            URLSession.shared.dataTask(with: requestURL) { data, response, error in
                if let error = error {
                    callback.call(withArguments: [error.localizedDescription, NSNull()])
                } else if let data = data, let body = String(data: data, encoding: .utf8) {
                    callback.call(withArguments: [NSNull(), body])
                } else {
                    callback.call(withArguments: ["Error: No data", NSNull()])
                }
            }.resume()
        }
        context.setObject(unsafeBitCast(fetch, to: AnyObject.self),
                          forKeyedSubscript: "httpFetch" as NSString)

        // Player control bridge
        context.setObject({ (command: String) in
            DispatchQueue.main.async {
                switch command {
                case "play":  PlaybackService.shared.play()
                case "pause": PlaybackService.shared.pause()
                case "toggle": PlaybackService.shared.togglePlayPause()
                default: print("[StreamGo JS] Unknown command: \(command)")
                }
            }
        } as @convention(block) (String) -> Void, forKeyedSubscript: "playerControl" as NSString)
    }

    // MARK: - Script Management

    func loadSavedScripts() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: scriptsDirectory,
            includingPropertiesForKeys: nil
        ) else { return }

        scripts = files.compactMap { url in
            guard url.pathExtension == "js",
                  let content = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return JSScript(
                name: url.deletingPathExtension().lastPathComponent,
                content: content,
                fileURL: url
            )
        }
    }

    func saveScript(_ name: String, content: String) {
        let url = scriptsDirectory.appendingPathComponent("\(name).js")
        try? content.write(to: url, atomically: true, encoding: .utf8)
        loadSavedScripts()
    }

    func deleteScript(_ script: JSScript) {
        try? FileManager.default.removeItem(at: script.fileURL)
        loadSavedScripts()
    }

    func importScript(from url: URL) {
        let dest = scriptsDirectory.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.copyItem(at: url, to: dest)
        loadSavedScripts()
    }

    // MARK: - Execution

    @discardableResult
    func execute(_ script: JSScript) -> String {
        isExecuting = true
        consoleOutput = "[StreamGo] Running: \(script.name)\n"

        let result = context.evaluateScript(script.content)
        let resultString = result?.toString() ?? "undefined"

        consoleOutput += "\n→ \(resultString)"
        isExecuting = false
        return resultString
    }

    func executeRaw(_ code: String) -> String {
        let result = context.evaluateScript(code)
        return result?.toString() ?? "undefined"
    }
}

// MARK: - Script Model

struct JSScript: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var content: String
    var fileURL: URL

    init(id: UUID = UUID(), name: String, content: String, fileURL: URL) {
        self.id = id
        self.name = name
        self.content = content
        self.fileURL = fileURL
    }
}
