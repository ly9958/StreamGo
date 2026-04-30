import SwiftUI
import AVFoundation

/// Media library with poster-wall grid, stream URL input, and search.
struct MediaLibraryView: View {

    @StateObject private var playback = PlaybackService.shared
    @StateObject private var settings = PlaybackSettings.shared
    @StateObject private var fileTransfer = FileTransferService.shared

    @Binding var showPlayer: Bool

    @State private var searchText: String = ""
    @State private var showAddSheet: Bool = false
    @State private var streamURLString: String = ""
    @State private var streamTitle: String = ""
    @State private var playlist: [MediaItem] = []
    @State private var showDeleteAlert: Bool = false
    @State private var itemToDelete: MediaItem?

    private let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 120, maximum: 180), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                // Search bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("搜索视频...", text: $searchText)
                        .textFieldStyle(.plain)
                }
                .padding(10)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)

                if filteredItems.isEmpty && playlist.isEmpty {
                    emptyLibraryView
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filteredItems) { item in
                            posterCell(item)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }
            }
            .navigationTitle("媒体库")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                addStreamSheet
            }
            .alert("确认删除", isPresented: $showDeleteAlert) {
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    if let item = itemToDelete {
                        deleteItem(item)
                    }
                }
            } message: {
                Text("此操作不可撤销。")
            }
            .onAppear { syncFilesToLibrary() }
            .onChange(of: fileTransfer.localFiles) { _ in
                syncFilesToLibrary()
            }
        }
    }

    // MARK: - Poster Cell

    private func posterCell(_ item: MediaItem) -> some View {
        Button {
            playback.playlist = filteredItems
            playback.currentIndex = filteredItems.firstIndex(of: item) ?? 0
            playback.load(item: item)
            showPlayer = true
        } label: {
            VStack(spacing: 6) {
                // Thumbnail
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [Color.purple.opacity(0.7), Color.blue.opacity(0.7)]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .aspectRatio(16.0 / 11.0, contentMode: .fit)

                    Image(systemName: item.isStream ? "antenna.radiowaves.left.and.right" : "film")
                        .font(.title)
                        .foregroundColor(.white.opacity(0.8))

                    // Duration badge
                    if let dur = item.duration, dur > 0 {
                        Text(formatDuration(dur))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(6)
                    }

                    // Protocol badge
                    if item.streamProtocol != .unknown && item.streamProtocol != .mp4 {
                        Text(item.streamProtocol.rawValue)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.orange)
                            .clipShape(Capsule())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(6)
                    }
                }

                // Title
                Text(item.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.primary)
                    .frame(maxHeight: 34)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                playback.load(item: item)
                showPlayer = true
            } label: {
                Label("播放", systemImage: "play.fill")
            }

            Button {
                streamURLString = item.url.absoluteString
                streamTitle = item.title
                showAddSheet = true
            } label: {
                Label("编辑", systemImage: "pencil")
            }

            Divider()

            Button(role: .destructive) {
                itemToDelete = item
                showDeleteAlert = true
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    // MARK: - Empty State

    private var emptyLibraryView: some View {
        VStack(spacing: 20) {
            Spacer().frame(height: 80)

            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 56))
                .foregroundColor(.purple.opacity(0.4))

            Text("媒体库为空")
                .font(.title2)
                .fontWeight(.semibold)

            Text("点击右上角 + 添加流媒体地址\n或通过 WiFi 传输视频文件")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button {
                showAddSheet = true
            } label: {
                Label("添加流媒体", systemImage: "plus.circle.fill")
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
            }
        }
    }

    // MARK: - Add Stream Sheet

    private var addStreamSheet: some View {
        NavigationStack {
            Form {
                Section("标题") {
                    TextField("视频名称", text: $streamTitle)
                }
                Section("流媒体地址") {
                    TextField("输入 RTMP / RTSP / HLS / MP4 地址", text: $streamURLString)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section {
                    HStack {
                        Text("协议:")
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(detectProtocol(streamURLString).rawValue)
                            .foregroundColor(.purple)
                    }
                }
                Section {
                    Button {
                        addStreamURL()
                    } label: {
                        Label("添加到媒体库", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(streamURLString.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("添加流媒体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") { showAddSheet = false }
                }
            }
        }
    }

    // MARK: - Helpers

    private var filteredItems: [MediaItem] {
        let items = playlist
        if searchText.isEmpty { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.url.absoluteString.localizedCaseInsensitiveContains(searchText)
        }
    }

    private func addStreamURL() {
        guard let url = URL(string: streamURLString.trimmingCharacters(in: .whitespaces)) else { return }
        let title = streamTitle.trimmingCharacters(in: .whitespaces).isEmpty
            ? url.lastPathComponent
            : streamTitle.trimmingCharacters(in: .whitespaces)

        let item = MediaItem(title: title, url: url)
        playlist.append(item)
        savePlaylist()

        streamURLString = ""
        streamTitle = ""
        showAddSheet = false
    }

    private func deleteItem(_ item: MediaItem) {
        playlist.removeAll { $0.id == item.id }
        savePlaylist()
    }

    private func savePlaylist() {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(playlist) {
            UserDefaults.standard.set(data, forKey: "streamgo_playlist")
        }
    }

    private func loadPlaylist() {
        guard let data = UserDefaults.standard.data(forKey: "streamgo_playlist") else { return }
        let decoder = JSONDecoder()
        playlist = (try? decoder.decode([MediaItem].self, from: data)) ?? []
    }

    private func syncFilesToLibrary() {
        loadPlaylist()

        // Add local video files not already in playlist
        for fileItem in fileTransfer.localFiles {
            let url = fileItem.url
            guard isVideoFile(url) else { continue }
            if !playlist.contains(where: { $0.url == url }) {
                let item = MediaItem(
                    title: url.deletingPathExtension().lastPathComponent,
                    url: url,
                    fileSize: fileItem.size
                )
                playlist.append(item)
            }
        }
        savePlaylist()
    }

    private func isVideoFile(_ url: URL) -> Bool {
        let videoExtensions = ["mp4", "mov", "m4v", "mkv", "avi", "ts", "m3u8", "flv"]
        return videoExtensions.contains(url.pathExtension.lowercased())
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let m = Int(seconds) / 60
        let s = Int(seconds) % 60
        return String(format: "%d:%02d", m, s)
    }

    private func detectProtocol(_ urlString: String) -> StreamProtocol {
        guard let url = URL(string: urlString) else { return .unknown }
        switch url.pathExtension.lowercased() {
        case "m3u8": return .hls
        case "mp4", "mov", "m4v": return .mp4
        default:
            switch url.scheme?.lowercased() {
            case "rtmp": return .rtmp
            case "rtsp": return .rtsp
            default: return .unknown
            }
        }
    }
}
