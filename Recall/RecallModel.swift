import Foundation
import Observation
import Photos
import SwiftUI

@MainActor
@Observable
final class RecallModel {
    enum Phase: Equatable {
        case welcome
        case denied
        case scanning
        case ready
        case empty
    }

    var phase: Phase = .welcome
    var stories: [DayStory] = []
    var totalPhotos = 0
    var analyzedPhotos = 0
    /// Photos in the current range that have on-device analysis (any session).
    var indexedPhotos = 0
    var analysisTarget = 0
    var isAnalyzing = false
    var isLimitedAccess = false

    /// moment id -> place name
    private(set) var placeNames: [String: String] = [:]

    @ObservationIgnored @AppStorage("placeNamesEnabled") var placeNamesEnabled = true
    @ObservationIgnored @AppStorage("daysBack") var daysBack = 90

    @ObservationIgnored private let library = PhotoLibrary.shared
    @ObservationIgnored private let analyzer = VisionAnalyzer()
    @ObservationIgnored private let cache = AnalysisCache()
    @ObservationIgnored private let namer = PlaceNamer()
    @ObservationIgnored private let engine = MomentEngine()
    @ObservationIgnored private var samples: [PhotoSample] = []
    @ObservationIgnored private var runID = UUID()

    init() {
        switch library.authorizationStatus {
        case .authorized, .limited: phase = .scanning
        case .denied, .restricted: phase = .denied
        default: phase = .welcome
        }
    }

    var analysisProgress: Double {
        analysisTarget == 0 ? 0 : Double(analyzedPhotos) / Double(analysisTarget)
    }

    // MARK: - Pipeline

    func requestAccessAndStart() async {
        let status = await library.requestAccess()
        guard status == .authorized || status == .limited else {
            phase = .denied
            return
        }
        phase = .scanning   // ScanningView kicks off refresh()
    }

    /// Pass 1 (metadata) runs inline and is fast; the slow on-device passes
    /// run in a detached-from-UI task so navigating never interrupts them.
    func refresh() async {
        let run = UUID()
        runID = run
        isLimitedAccess = library.authorizationStatus == .limited

        // Pass 1: metadata only. Instant, and already a useful timeline.
        samples = library.fetchSamples(daysBack: daysBack).map { $0.applying(cache[$0.id]) }
        totalPhotos = samples.count
        rebuild()
        guard !stories.isEmpty else { phase = .empty; return }
        phase = .ready

        Task { [weak self] in
            guard let self else { return }
            // Pass 2: on-device Vision on a few representative photos per moment.
            await self.analyzeRepresentatives(run: run)
            guard self.runID == run else { return }
            self.rebuild()
            // Pass 3: name the places of the moments that matter.
            await self.nameTopPlaces(run: run)
        }
    }

    private func rebuild() {
        stories = engine.stories(from: samples)
        indexedPhotos = samples.filter { cache[$0.id] != nil }.count
        for story in stories {
            for moment in story.moments {
                if let center = moment.center, let name = namer.cachedName(for: center) {
                    placeNames[moment.id] = name
                }
            }
        }
    }

    private func analyzeRepresentatives(run: UUID) async {
        let ids = stories.flatMap { $0.moments }.flatMap { representatives(of: $0) }
            .filter { cache[$0] == nil }
        guard !ids.isEmpty else { return }

        isAnalyzing = true
        analysisTarget = ids.count
        analyzedPhotos = 0
        defer { isAnalyzing = false }

        let index = Dictionary(uniqueKeysWithValues: samples.enumerated().map { ($0.element.id, $0.offset) })
        for (n, id) in ids.enumerated() {
            guard runID == run else { return }
            if let image = await library.image(for: id, pointSize: CGSize(width: 180, height: 180), scale: 2) {
                if let analysis = await analyzer.analyze(image) {
                    cache[id] = analysis
                    if let i = index[id] { samples[i] = samples[i].applying(analysis) }
                }
            }
            analyzedPhotos = n + 1
            // Refresh the ranking periodically so the UI improves as it learns.
            if (n + 1) % 40 == 0 {
                cache.save()
                rebuild()
            }
        }
        cache.save()
    }

    /// Favorites first, then evenly spaced picks: enough signal without
    /// running models over thousands of near-duplicate burst shots.
    private func representatives(of moment: Moment, limit: Int = 6) -> [String] {
        let favorites = moment.photos.filter(\.isFavorite).map(\.id)
        let others = moment.photos.filter { !$0.isFavorite }
        let slots = max(0, limit - favorites.count)
        guard slots > 0, !others.isEmpty else { return Array(favorites.prefix(limit)) }
        let step = max(1, others.count / slots)
        let spaced = stride(from: 0, to: others.count, by: step).prefix(slots).map { others[$0].id }
        return Array(favorites.prefix(limit)) + spaced
    }

    private func nameTopPlaces(run: UUID) async {
        guard placeNamesEnabled else { return }
        // The geocoder is rate-limited, so name the days that matter most
        // first: highlights get their names within seconds.
        let moments = stories.sorted { $0.score > $1.score }.prefix(45).map(\.topMoment)
        for moment in moments {
            guard runID == run, let center = moment.center, placeNames[moment.id] == nil else { continue }
            let wasCached = namer.cachedName(for: center) != nil
            if let name = await namer.name(for: center) {
                placeNames[moment.id] = name
            }
            if !wasCached { try? await Task.sleep(for: .milliseconds(1300)) }
        }
    }

    func placeName(for moment: Moment) async {
        guard placeNamesEnabled, placeNames[moment.id] == nil, let center = moment.center else { return }
        if let name = await namer.name(for: center) { placeNames[moment.id] = name }
    }

    func clearIndex() async {
        cache.clear()
        stories = []
        placeNames = [:]
        phase = .scanning   // ScanningView kicks off refresh()
    }

    // MARK: - Presentation helpers

    func title(for moment: Moment) -> String {
        placeNames[moment.id] ?? Self.timeOfDay(moment.start)
    }

    static func timeOfDay(_ date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Morning"
        case 12..<17: return "Afternoon"
        case 17..<21: return "Evening"
        default: return "Night"
        }
    }
}
