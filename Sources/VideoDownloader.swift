import Foundation
import Photos
import SwiftUI
import UIKit
import WebKit

final class VideoDownloadManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    struct StatusBanner: Equatable {
        let message: String
        let isError: Bool
        let savedFileURL: URL?
    }

    @Published var isDownloading = false
    @Published var progress: Double = 0
    @Published var activeFileName: String?
    @Published var statusBanner: StatusBanner?

    private var urlSession: URLSession?
    private let filenamesLock = NSLock()
    private var pendingFilenames: [Int: String] = [:]
    private var dismissWorkItem: DispatchWorkItem?

    override init() {
        super.init()
        let config = URLSessionConfiguration.default
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    func download(url: URL, suggestedFilename: String? = nil, cookieStore: WKHTTPCookieStore? = nil) {
        let resolvedName = Self.sanitizeFilename(
            suggestedFilename,
            fallbackURL: url
        )

        DispatchQueue.main.async {
            self.dismissWorkItem?.cancel()
            self.isDownloading = true
            self.progress = 0
            self.activeFileName = resolvedName
            self.statusBanner = nil
        }

        let startTask: ([HTTPCookie]) -> Void = { [weak self] cookies in
            guard let self, let session = self.urlSession else { return }
            var request = URLRequest(url: url)
            request.setValue("https://boards.4chan.org/", forHTTPHeaderField: "Referer")
            request.setValue(
                "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
                forHTTPHeaderField: "User-Agent"
            )
            if !cookies.isEmpty {
                let headers = HTTPCookie.requestHeaderFields(with: cookies)
                for (key, value) in headers {
                    request.setValue(value, forHTTPHeaderField: key)
                }
            }
            let task = session.downloadTask(with: request)
            self.setPendingFilename(resolvedName, for: task.taskIdentifier)
            task.resume()
        }

        if let cookieStore {
            DispatchQueue.main.async {
                cookieStore.getAllCookies { cookies in
                    startTask(cookies)
                }
            }
        } else {
            startTask([])
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let ratio = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
        DispatchQueue.main.async {
            self.progress = ratio
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let filename = popPendingFilename(for: downloadTask.taskIdentifier)
            ?? Self.sanitizeFilename(downloadTask.response?.suggestedFilename, fallbackURL: downloadTask.originalRequest?.url)

        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            showBanner(message: "Error HTTP \(httpResponse.statusCode) al descargar", isError: true, savedFileURL: nil)
            return
        }

        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "_" + filename)
        do {
            try FileManager.default.moveItem(at: location, to: tempCopy)
            handleDownloadedFile(at: tempCopy, preferredFilename: filename)
        } catch {
            showBanner(message: "Error al preparar archivo: \(error.localizedDescription)", isError: true, savedFileURL: nil)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        _ = popPendingFilename(for: task.taskIdentifier)
        if let error {
            showBanner(message: "Error de descarga: \(error.localizedDescription)", isError: true, savedFileURL: nil)
        }
    }

    private func setPendingFilename(_ name: String, for taskId: Int) {
        filenamesLock.lock()
        pendingFilenames[taskId] = name
        filenamesLock.unlock()
    }

    private func popPendingFilename(for taskId: Int) -> String? {
        filenamesLock.lock()
        defer { filenamesLock.unlock() }
        return pendingFilenames.removeValue(forKey: taskId)
    }

    func handleDownloadedFile(at tempURL: URL, preferredFilename: String) {
        let safeName = Self.sanitizeFilename(preferredFilename, fallbackURL: tempURL)

        let savedURL: URL
        do {
            savedURL = try saveToAppDocuments(from: tempURL, filename: safeName)
        } catch {
            showBanner(message: "No se pudo guardar el video: \(error.localizedDescription)", isError: true, savedFileURL: nil)
            return
        }

        if UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(savedURL.path) {
            saveVideoToPhotosLibrary(fileURL: savedURL, displayName: safeName)
        } else {
            showBanner(
                message: "Guardado en Archivos > 4chan: \(safeName)",
                isError: false,
                savedFileURL: savedURL
            )
            DispatchQueue.main.async {
                self.presentShareSheet(for: savedURL)
            }
        }
    }

    func dismissBanner() {
        DispatchQueue.main.async {
            self.dismissWorkItem?.cancel()
            self.statusBanner = nil
        }
    }

    func presentShareSheet(for fileURL: URL) {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        guard var topController = keyWindow?.rootViewController else {
            return
        }
        while let presented = topController.presentedViewController {
            topController = presented
        }

        let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = topController.view
            popover.sourceRect = CGRect(
                x: topController.view.bounds.midX,
                y: topController.view.bounds.maxY - 60,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }
        topController.present(activityVC, animated: true)
    }

    private func saveVideoToPhotosLibrary(fileURL: URL, displayName: String) {
        let performSave = {
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .video, fileURL: fileURL, options: nil)
            }) { [weak self] success, error in
                if success {
                    self?.showBanner(
                        message: "Guardado en Fotos y Archivos: \(displayName)",
                        isError: false,
                        savedFileURL: fileURL
                    )
                } else {
                    self?.showBanner(
                        message: "Guardado en Archivos (\(error?.localizedDescription ?? "Fotos no disponible"))",
                        isError: false,
                        savedFileURL: fileURL
                    )
                    DispatchQueue.main.async {
                        self?.presentShareSheet(for: fileURL)
                    }
                }
            }
        }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            switch status {
            case .authorized, .limited:
                performSave()
            default:
                self?.showBanner(
                    message: "Guardado en Archivos > 4chan: \(displayName)",
                    isError: false,
                    savedFileURL: fileURL
                )
                DispatchQueue.main.async {
                    self?.presentShareSheet(for: fileURL)
                }
            }
        }
    }

    private func saveToAppDocuments(from sourceURL: URL, filename: String) throws -> URL {
        let fm = FileManager.default
        let docsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let baseName = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension

        var candidate = docsDir.appendingPathComponent(filename)
        var index = 1
        while fm.fileExists(atPath: candidate.path) {
            let suffix = ext.isEmpty ? "\(baseName)_\(index)" : "\(baseName)_\(index).\(ext)"
            candidate = docsDir.appendingPathComponent(suffix)
            index += 1
        }

        if sourceURL.standardizedFileURL == candidate.standardizedFileURL {
            return candidate
        }
        try fm.moveItem(at: sourceURL, to: candidate)
        return candidate
    }

    private func showBanner(message: String, isError: Bool, savedFileURL: URL?) {
        DispatchQueue.main.async {
            self.isDownloading = false
            self.progress = 0
            self.activeFileName = nil
            self.statusBanner = StatusBanner(
                message: message,
                isError: isError,
                savedFileURL: savedFileURL
            )

            self.dismissWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.statusBanner = nil
            }
            self.dismissWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: item)
        }
    }

    static func sanitizeFilename(_ raw: String?, fallbackURL: URL?) -> String {
        let fallbackName = fallbackURL?.lastPathComponent.isEmpty == false
            ? fallbackURL!.lastPathComponent
            : "4chan_video.webm"
        let urlExt = fallbackURL?.pathExtension ?? ""

        let trimmed = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "\\", with: "_")

        var chosen = trimmed.isEmpty ? fallbackName : trimmed
        if (chosen as NSString).pathExtension.isEmpty, !urlExt.isEmpty {
            chosen += ".\(urlExt)"
        }
        return chosen
    }
}
