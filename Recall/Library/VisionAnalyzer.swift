import Foundation
import UIKit
import Vision
import os

/// What the on-device models learned about one photo.
struct PhotoAnalysis: Codable, Sendable {
    var aesthetic: Double?
    var isUtility: Bool
    var faceCount: Int
}

/// Runs Apple's on-device Vision models on downsampled thumbnails.
/// Nothing here touches the network.
struct VisionAnalyzer {
    static let log = Logger(subsystem: "io.github.vritika0703.recall", category: "vision")

    /// nil when no model could run (e.g. in the Simulator), so the caller
    /// retries later instead of caching an empty result as if it were real.
    func analyze(_ image: UIImage) async -> PhotoAnalysis? {
        guard let cgImage = image.cgImage else { return nil }

        var aesthetic: Double?
        var isUtility = false
        // Apple's on-device models need real hardware; the iOS Simulator can't
        // run them. Fail soft so the metadata-only ranking still works.
        do {
            let scores = try await CalculateImageAestheticsScoresRequest().perform(on: cgImage)
            aesthetic = Double(scores.overallScore)
            isUtility = scores.isUtility
        } catch {
            Self.log.info("Aesthetics unavailable: \(error.localizedDescription, privacy: .public)")
        }

        var faces: [FaceObservation] = []
        var facesRan = false
        do {
            faces = try await DetectFaceRectanglesRequest().perform(on: cgImage)
            facesRan = true
        } catch {
            Self.log.info("Face detection unavailable: \(error.localizedDescription, privacy: .public)")
        }
        // Ignore crowds in the background, but keep the people you were with,
        // even in full-length group shots (a face ~3% of the frame's width).
        let meaningfulFaces = faces.filter { $0.boundingBox.width * $0.boundingBox.height > 0.0008 }

        guard aesthetic != nil || facesRan else { return nil }
        return PhotoAnalysis(aesthetic: aesthetic, isUtility: isUtility, faceCount: meaningfulFaces.count)
    }
}

/// A tiny on-device index so each photo is analyzed only once.
/// Stored in Application Support and excluded from backups.
final class AnalysisCache {
    private var entries: [String: PhotoAnalysis] = [:]
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.url = dir.appendingPathComponent("analysis-index.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: PhotoAnalysis].self, from: data) {
            entries = decoded
        }
    }

    subscript(id: String) -> PhotoAnalysis? {
        get { entries[id] }
        set { entries[id] = newValue }
    }

    func save() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: url, options: [.atomic, .completeFileProtection])
            var fileURL = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? fileURL.setResourceValues(values)
        }
    }

    func clear() {
        entries = [:]
        try? FileManager.default.removeItem(at: url)
    }
}

extension PhotoSample {
    func applying(_ analysis: PhotoAnalysis?) -> PhotoSample {
        guard let analysis else { return self }
        var copy = self
        copy.aesthetic = analysis.aesthetic
        copy.isUtility = analysis.isUtility
        copy.faceCount = analysis.faceCount
        return copy
    }
}
