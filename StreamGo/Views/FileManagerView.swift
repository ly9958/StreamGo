import SwiftUI
import UniformTypeIdentifiers

/// File management — WiFi transfer, iTunes file sharing, local browser.
struct FileManagerView: View {

    @StateObject private var fileTransfer = FileTransferService.shared
    @StateObject private var settings = PlaybackSettings.shared
    @State private var showDocumentPicker: Bool = false
    @State private var showShareSheet: Bool = false
    @State private var shareURL: URL?
    @State private var selectedFile: FileItem?
    @State private var showDeleteAlert: Bool = false
    @State private var showWiFiSheet: Bool = false

    var body: some View {
        NavigationStack {
            List {
                // WiFi transfer section
                Section {
                    wifiTransferRow
                } header: {
                    Text("WiFi 传输")
                }

                // Local files section
                Section {
                    if fileTransfer.localFiles.isEmpty {
                        emptyFilesView
                    } else {
                        ForEach(fileTransfer.localFiles) { item in
                            fileRow(item)
                        }
                        .onDelete(perform: deleteFiles)
                    }
                } header: {
                    HStack {
                        Text("本地文件")
                        Spacer()
                        Text("\(fileTransfer.localFiles.count) 个文件")
                            .font(.caption)
                    }
                }

                // Transfer log
                if !fileTransfer.transferLog.isEmpty {
                    Section("传输日志") {
                        ForEach(fileTransfer.transferLog.suffix(20), id: \.self) { log in
                            Text(log)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("文件管理")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showDocumentPicker = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showWiFiSheet) {
                wifiTransferPage
            }
            .sheet(isPresented: $showDocumentPicker) {
                DocumentPicker { urls in
                    for url in urls {
                        fileTransfer.importFileFromPicker(url)
                    }
                    fileTransfer.refreshLocalFiles()
                }
            }
            .alert("确认删除", isPresented: $showDeleteAlert) {
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    if let file = selectedFile {
                        fileTransfer.deleteFile(file)
                    }
                }
            }
            .onAppear { fileTransfer.refreshLocalFiles() }
        }
    }

    // MARK: - WiFi Transfer Row

    private var wifiTransferRow: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WiFi 无线传输")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text(fileTransfer.isServerRunning
                         ? fileTransfer.serverURL
                         : "开启后在电脑浏览器中访问该地址传输文件")
                        .font(.caption)
                        .foregroundColor(fileTransfer.isServerRunning ? .green : .secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { fileTransfer.isServerRunning },
                    set: { $0 ? fileTransfer.startServer() : fileTransfer.stopServer() }
                ))
                .tint(.purple)
            }

            if fileTransfer.isServerRunning {
                Button {
                    showWiFiSheet = true
                } label: {
                    Label("打开 WiFi 传输页面", systemImage: "safari")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .tint(.purple)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - File Row

    private func fileRow(_ item: FileItem) -> some View {
        HStack(spacing: 12) {
            // File icon
            Image(systemName: iconForExtension(item.url.pathExtension))
                .font(.title3)
                .foregroundColor(.purple)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.subheadline)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(item.formattedSize)
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    if let date = item.modificationDate {
                        Text(date, style: .date)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            // Share
            Button {
                shareURL = fileTransfer.shareFile(item)
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.callout)
            }
        }
        .contextMenu {
            Button {
                shareURL = fileTransfer.shareFile(item)
            } label: {
                Label("分享", systemImage: "square.and.arrow.up")
            }
            Button(role: .destructive) {
                selectedFile = item
                showDeleteAlert = true
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private var emptyFilesView: some View {
        HStack {
            Spacer()
            VStack(spacing: 8) {
                Image(systemName: "tray")
                    .font(.title2)
                    .foregroundColor(.secondary)
                Text("暂无文件")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("通过 WiFi 传输或 iTunes 文件共享导入视频")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 24)
            Spacer()
        }
    }

    // MARK: - WiFi Transfer Page

    private var wifiTransferPage: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if fileTransfer.isServerRunning, let url = URL(string: fileTransfer.serverURL) {
                    // QR code placeholder
                    VStack(spacing: 12) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 100))
                            .foregroundColor(.purple)

                        Text("在电脑浏览器中访问:")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        Text(fileTransfer.serverURL)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.purple)

                        Text("确保 iPhone 与电脑连接同一 WiFi")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Divider().padding(.vertical)

                        Text("或直接扫码访问:")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("WiFi 传输未开启")
                            .font(.headline)
                        Button("开启服务") {
                            fileTransfer.startServer()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                    }
                }
            }
            .navigationTitle("WiFi 传输")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showWiFiSheet = false }
                }
            }
        }
    }

    // MARK: - Helpers

    private func deleteFiles(at offsets: IndexSet) {
        for index in offsets {
            fileTransfer.deleteFile(fileTransfer.localFiles[index])
        }
    }

    private func iconForExtension(_ ext: String) -> String {
        switch ext.lowercased() {
        case "mp4", "mov", "m4v", "mkv", "avi": return "film"
        case "mp3", "aac", "wav", "flac": return "music.note"
        case "m3u8": return "list.bullet.rectangle"
        case "srt", "ass", "vtt": return "captions.bubble"
        default: return "doc"
        }
    }
}

// MARK: - Document Picker (UIKit bridge)

struct DocumentPicker: UIViewControllerRepresentable {
    var onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [
            .movie, .audiovisualContent, .mpeg4Movie, .quickTimeMovie,
            .data, .plainText, .sourceCode, .javaScript
        ]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        init(onPick: @escaping ([URL]) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}

// MARK: - FileTransferService extension for document picker import

extension FileTransferService {
    func importFileFromPicker(_ url: URL) {
        let dest = documentsURL.appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.copyItem(at: url, to: dest)
        log("Imported: \(url.lastPathComponent)")
    }
}
