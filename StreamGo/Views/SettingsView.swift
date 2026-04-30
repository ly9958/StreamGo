import SwiftUI

/// Settings — all premium features shown as Permanently Unlocked.
/// No in-app purchase logic or gating anywhere in this view.
struct SettingsView: View {

    @StateObject private var settings = PlaybackSettings.shared
    @State private var showResetAlert: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                // ── Playback ──────────────────────────
                Section {
                    // Default speed
                    Picker("默认速度", selection: $settings.playbackSpeed) {
                        ForEach(settings.availableSpeeds, id: \.self) { speed in
                            Text("\(String(format: "%.2f", speed))x").tag(speed)
                        }
                    }

                    Picker("解码模式", selection: $settings.preferredDecoder) {
                        ForEach(DecoderMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    Picker("播放模式", selection: $settings.playlistMode) {
                        ForEach(PlaylistMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.sfSymbol).tag(mode)
                        }
                    }

                    Toggle("自动播放下一个", isOn: $settings.autoPlayNext)
                    Toggle("恢复上次播放进度", isOn: $settings.resumePlayback)
                } header: {
                    Text("播放设置")
                }

                // ── Premium Features — All Permanently Unlocked ──
                Section {
                    featureRow("画中画 (PiP)", icon: "pip", isEnabled: true)
                    featureRow("后台播放", icon: "music.note.list", isEnabled: true)
                    featureRow("后台录像", icon: "record.circle", isEnabled: true)
                    featureRow("多窗口播放", icon: "square.on.square", isEnabled: true)
                    featureRow("JS 脚本引擎", icon: "curlybraces", isEnabled: true)
                    featureRow("实时录制", icon: "camera.badge.ellipsis", isEnabled: true)
                    featureRow("WiFi 文件传输", icon: "wifi", isEnabled: true)
                } header: {
                    Text("高级功能")
                } footer: {
                    Text("以上全部功能已永久解锁，无需内购。")
                        .foregroundColor(.green)
                }

                // ── Network ────────────────────────────
                Section {
                    HStack {
                        Text("缓冲区大小")
                        Spacer()
                        Text("\(settings.streamBufferSize) KB")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("超时时间")
                        Spacer()
                        Text("\(Int(settings.streamTimeout)) 秒")
                            .foregroundColor(.secondary)
                    }
                    Toggle("使用代理", isOn: $settings.useProxy)
                    if settings.useProxy {
                        TextField("代理地址", text: $settings.proxyHost)
                        HStack {
                            Text("端口")
                            Spacer()
                            TextField("1080", value: $settings.proxyPort, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } header: {
                    Text("网络设置")
                }

                // ── Appearance ─────────────────────────
                Section {
                    Toggle("深色模式", isOn: $settings.isDarkMode)

                    Picker("海报列数", selection: $settings.posterGridColumns) {
                        Text("2 列").tag(2)
                        Text("3 列").tag(3)
                        Text("4 列").tag(4)
                    }

                    Toggle("显示隐藏文件", isOn: $settings.showHiddenFiles)
                } header: {
                    Text("外观")
                }

                // ── About ──────────────────────────────
                Section {
                    HStack {
                        Text("应用名称")
                        Spacer()
                        Text("StreamGo")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("2.0.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("构建目标")
                        Spacer()
                        Text("TrollStore (巨魔)")
                            .foregroundColor(.purple)
                    }
                    HStack {
                        Text("功能状态")
                        Spacer()
                        Text("全功能已解锁")
                            .foregroundColor(.green)
                    }
                } header: {
                    Text("关于")
                }

                // ── Reset ──────────────────────────────
                Section {
                    Button {
                        showResetAlert = true
                    } label: {
                        Label("重置所有设置", systemImage: "arrow.triangle.2.circlepath")
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("设置")
            .alert("重置设置", isPresented: $showResetAlert) {
                Button("取消", role: .cancel) {}
                Button("重置", role: .destructive) {
                    resetAllSettings()
                }
            } message: {
                Text("所有设置将恢复为默认值，此操作不可撤销。")
            }
        }
    }

    // MARK: - Feature Row

    @ViewBuilder
    private func featureRow(_ title: String, icon: String, isEnabled: Bool) -> some View {
        HStack {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundColor(isEnabled ? .purple : .secondary)
            Text(title)
            Spacer()
            Text(isEnabled ? "已解锁" : "已锁定")
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(isEnabled ? Color.green.opacity(0.15) : Color.secondary.opacity(0.15))
                .foregroundColor(isEnabled ? .green : .secondary)
                .clipShape(Capsule())
        }
    }

    private func resetAllSettings() {
        settings.playbackSpeed = 1.0
        settings.preferredDecoder = .auto
        settings.autoPlayNext = true
        settings.resumePlayback = true
        settings.playlistMode = .sequential
        settings.isDarkMode = true
        settings.posterGridColumns = 3
        settings.showHiddenFiles = false
        settings.streamBufferSize = 4096
        settings.streamTimeout = 30
        settings.useProxy = false
        settings.proxyHost = ""
        settings.proxyPort = 1080
        settings.save()
    }
}
