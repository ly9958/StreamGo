import SwiftUI

/// Root view — bottom tab navigation with four tabs.
/// All features permanently unlocked.
struct MainTabView: View {

    @StateObject private var settings = PlaybackSettings.shared
    @StateObject private var playback = PlaybackService.shared
    @State private var selectedTab: Tab = .library
    @State private var showPlayer: Bool = false

    enum Tab: String, CaseIterable {
        case library = "媒体库"
        case player = "播放"
        case files = "文件"
        case settings = "设置"

        var icon: String {
            switch self {
            case .library:  return "play.rectangle.on.rectangle"
            case .player:   return "play.circle"
            case .files:    return "folder"
            case .settings: return "gearshape"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                MediaLibraryView(showPlayer: $showPlayer)
                    .tabItem {
                        Label(Tab.library.rawValue, systemImage: Tab.library.icon)
                    }
                    .tag(Tab.library)

                NavigationStack {
                    VStack {
                        if playback.currentItem != nil {
                            PlayerView()
                        } else {
                            PlaceholderStreamView()
                        }
                    }
                    .navigationTitle("播放器")
                }
                .tabItem {
                    Label(Tab.player.rawValue, systemImage: Tab.player.icon)
                }
                .tag(Tab.player)

                FileManagerView()
                    .tabItem {
                        Label(Tab.files.rawValue, systemImage: Tab.files.icon)
                    }
                    .tag(Tab.files)

                SettingsView()
                    .tabItem {
                        Label(Tab.settings.rawValue, systemImage: Tab.settings.icon)
                    }
                    .tag(Tab.settings)
            }
            .tint(Color.purple)

            // Mini-player bar when playing from library
            if playback.currentItem != nil && selectedTab != .player {
                miniPlayerBar
            }
        }
        .preferredColorScheme(settings.isDarkMode ? .dark : .light)
    }

    // MARK: - Mini Player Bar

    private var miniPlayerBar: some View {
        Button {
            selectedTab = .player
        } label: {
            HStack(spacing: 12) {
                // Thumbnail placeholder
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.purple.opacity(0.5))
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.caption2)
                            .foregroundColor(.white)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(playback.currentItem?.title ?? "未命名")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .foregroundColor(.primary)
                    Text(playback.isPlaying ? "正在播放" : "已暂停")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    playback.togglePlayPause()
                } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .foregroundColor(.purple)
                }

                Button {
                    playback.playNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.title3)
                        .foregroundColor(.purple)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 8)
            .padding(.bottom, 80)
        }
    }
}

// MARK: - Placeholder when no stream loaded

struct PlaceholderStreamView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "play.circle")
                .font(.system(size: 64))
                .foregroundColor(.purple.opacity(0.6))

            Text("未加载流媒体")
                .font(.title3)
                .fontWeight(.medium)

            Text("在「媒体库」中选择视频或输入流媒体地址开始播放")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }
}
