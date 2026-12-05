import SwiftUI

@main
struct ChanClientApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    private let homeURL = URL(string: "https://www.4chan.org/")!
    private static let videoExtensions: Set<String> = ["webm", "mp4", "mov", "m4v"]

    @StateObject private var downloadManager = VideoDownloadManager()
    @State private var backgroundColor = Color(red: 1.0, green: 1.0, blue: 238.0 / 255.0)
    @State private var isDarkTheme = false
    @State private var currentURL: URL?
    @State private var canGoBack = false

    private var isViewingDirectVideo: Bool {
        guard let ext = currentURL?.pathExtension.lowercased() else { return false }
        return Self.videoExtensions.contains(ext)
    }

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            WebView(
                url: homeURL,
                downloadManager: downloadManager,
                onThemeChange: { rgbColor, isDark in
                    backgroundColor = rgbColor
                    isDarkTheme = isDark
                },
                onNavigationStateChange: { url, canBack in
                    currentURL = url
                    canGoBack = canBack
                }
            )
            .ignoresSafeArea()

            VStack(spacing: 10) {
                if downloadManager.isDownloading {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            ProgressView()
                                .tint(.white)
                            Text(
                                downloadManager.isConverting
                                ? "Convirtiendo a MP4: \(downloadManager.activeFileName ?? "")"
                                : (downloadManager.activeFileName ?? "Descargando video...")
                            )
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            if !downloadManager.isConverting {
                                Text("\(Int(downloadManager.progress * 100))%")
                                    .font(.caption2.monospacedDigit())
                                    .opacity(0.85)
                            }
                        }
                        if !downloadManager.isConverting {
                            ProgressView(value: downloadManager.progress)
                                .progressViewStyle(.linear)
                                .tint(.green)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .environment(\.colorScheme, .dark)
                    .shadow(radius: 6)
                } else if let banner = downloadManager.statusBanner {
                    HStack(spacing: 10) {
                        Image(systemName: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(banner.isError ? .yellow : .green)
                        Text(banner.message)
                            .font(.caption.weight(.medium))
                            .lineLimit(2)
                        if let fileURL = banner.savedFileURL {
                            Button("Compartir") {
                                downloadManager.presentShareSheet(for: fileURL)
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.cyan)
                        }
                        Button {
                            downloadManager.dismissBanner()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.colorScheme, .dark)
                    .shadow(radius: 6)
                }

                Spacer()

                if isViewingDirectVideo, let videoURL = currentURL {
                    HStack(spacing: 12) {
                        if canGoBack {
                            Button {
                                NotificationCenter.default.post(name: .chanWebViewGoBack, object: nil)
                            } label: {
                                Label("Atrás", systemImage: "chevron.left")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(.white)
                        }

                        Button {
                            downloadManager.download(url: videoURL)
                        } label: {
                            Label("Descargar video", systemImage: "arrow.down.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(red: 17.0 / 255.0, green: 119.0 / 255.0, blue: 67.0 / 255.0).opacity(0.94), in: Capsule())
                    .shadow(radius: 8)
                    .padding(.bottom, 12)
                }
            }
            .padding(.top, 8)
            .padding(.horizontal, 16)
        }
        .preferredColorScheme(isDarkTheme ? .dark : .light)
    }
}

extension Notification.Name {
    static let chanWebViewGoBack = Notification.Name("chanWebViewGoBack")
}
