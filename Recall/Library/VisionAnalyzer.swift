import Foundation
import UIKit
import Vision

/// What the on-device models learned about one photo.
struct PhotoAnalysis: Codable, Sendable {
    var aesthetic: Double?
    var isUtility: Bool
    var faceCount: Int
}

/// Runs Apple's on-device Vision models on downsampled thumbnails.
/// Nothing here touches the network.
struct VisionAnalyzer {
    func analyze(_ image: UIImage) async -> PhotoAnalysis {
        guard let cgImage = image.cgImage else {
            return PhotoAnalysis(aesthetic: nil, isUtility: false, faceCount: 0)
        }

        var aesthetic: Double?
        var isUtility = false
        // The aesthetics model is unavailable on some simulators; fail soft.
        if let scores = try? await CalculateImageAestheticsScoresRequest().perform(on: cgImage) {
            aesthetic = Double(scores.overallScore)
            isUtility = scores.isUtility
        }

        let faces = (try? await DetectFaceRectanglesRequest().perform(on: cgImage)) ?? []
        // Ignore tiny background faces: we care about the people you were with.
        let meaningfulFaces = faces.filter { $0.boundingBox.width * $0.boundingBox.height > 0.01 }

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
