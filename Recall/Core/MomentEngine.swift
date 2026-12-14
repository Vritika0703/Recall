import Foundation

/// Tunable knobs for the ranking engine.
public struct EngineConfig: Sendable {
    /// A gap longer than this starts a new moment.
    public var maxTimeGap: TimeInterval = 90 * 60
    /// Moving further than this from the moment's center starts a new moment.
    public var maxDistance: Double = 1_200
    /// Distance from home (km) at which "far from home" saturates.
    public var farKm: Double = 25

    public init() {}
}

/// Turns a flat camera roll into ranked moments and day stories.
///
/// The pipeline is deliberately simple and explainable:
/// 1. drop noise (screenshots, receipts)
/// 2. cluster photos into moments by time gaps and movement
/// 3. infer "home" as the place seen on the most distinct days
/// 4. score each moment from transparent signals and record *why*
/// 5. roll moments up into days and pick a highlight per week
public struct MomentEngine: Sendable {
    public var config: EngineConfig
    public var calendar: Calendar

    public init(config: EngineConfig = EngineConfig(), calendar: Calendar = .current) {
        self.config = config
        self.calendar = calendar
    }

    // MARK: - Public API

    public func stories(from samples: [PhotoSample]) -> [DayStory] {
        let photos = samples.filter { !$0.isNoise }.sorted { $0.date < $1.date }
        guard !photos.isEmpty else { return [] }

        let places = PlaceMemory(photos: photos, calendar: calendar)
        let moments = cluster(photos).map { score($0, places: places) }

        let byDay = Dictionary(grouping: moments) { calendar.startOfDay(for: $0.start) }
        var days: [DayStory] = byDay.map { day, moments in
            let ranked = moments.sorted { $0.score > $1.score }
            // A day is as good as its best moment, plus a little credit for a full day.
            let rest = ranked.dropFirst().reduce(0) { $0 + $1.score }
            let score = min(100, ranked[0].score + 0.15 * rest)
            return DayStory(day: day, moments: ranked, score: score, isWeekHighlight: false)
        }

        markWeekHighlights(&days)
        return days.sorted { $0.day > $1.day }
    }

    // MARK: - Clustering

    func cluster(_ photos: [PhotoSample]) -> [[PhotoSample]] {
        var clusters: [[PhotoSample]] = []
        var current: [PhotoSample] = []
        var center: GeoPoint?

        for photo in photos {
            if let last = current.last {
                let gap = photo.date.timeIntervalSince(last.date)
                var moved = 0.0
                if let center, let loc = photo.location { moved = center.distance(to: loc) }
                let newDay = !calendar.isDate(photo.date, inSameDayAs: last.date)
                if gap > config.maxTimeGap || moved > config.maxDistance || newDay {
                    clusters.append(current)
                    current = []
                    center = nil
                }
            }
            current.append(photo)
            center = Self.centroid(of: current)
        }
        if !current.isEmpty { clusters.append(current) }
        return clusters
    }

    static func centroid(of photos: [PhotoSample]) -> GeoPoint? {
        let points = photos.compactMap(\.location)
        guard !points.isEmpty else { return nil }
        let lat = points.map(\.latitude).reduce(0, +) / Double(points.count)
        let lon = points.map(\.longitude).reduce(0, +) / Double(points.count)
        return GeoPoint(latitude: lat, longitude: lon)
    }

    // MARK: - Scoring

    func score(_ photos: [PhotoSample], places: PlaceMemory) -> Moment {
        let start = photos.first!.date
        let end = photos.last!.date
        let center = Self.centroid(of: photos)
        let minutes = Int(end.timeIntervalSince(start) / 60)
        var reasons: [Reason] = []

        // 1. Volume: people photograph what matters to them. Log-scaled so a
        //    300-photo concert doesn't drown out everything else.
        let volume = min(1, log2(1 + Double(photos.count)) / log2(31))

        // 2. Intensity: a burst of photos in a short window.
        if photos.count >= 8 && minutes <= 45 {
            reasons.append(.burst(count: photos.count, minutes: minutes))
        }
        let intensity = photos.count >= 8 ? min(1, Double(photos.count) / Double(max(minutes, 5)) / 0.5) : 0

        // 3. Explicit signal: favorites.
        let favorites = photos.filter(\.isFavorite).count
        if favorites > 0 { reasons.append(.favorites(favorites)) }
        let favoriteSignal = min(1, Double(favorites) / 2)

        // 4. Novelty: far from home, or a place rarely visited.
        var novelty = 0.0
        if let center {
            let km = places.home.map { center.distance(to: $0) / 1000 } ?? 0
            let isNew = places.daysSeen(center) <= 1 && places.distinctDays >= 3
            if isNew { reasons.append(.newPlace) }
            if km >= 2 { reasons.append(.farFromHome(km: km)) }
            novelty = 0.5 * min(1, km / config.farKm) + (isNew ? 0.5 : 0)
        }

        // 5. People (on-device face detection).
        let withFaces = photos.filter { $0.faceCount > 0 }.count
        let peopleSignal = Double(withFaces) / Double(photos.count)
        if withFaces > 0 && peopleSignal >= 0.3 {
            reasons.append(.people(photos.map(\.faceCount).max() ?? 1))
        }

        // 6. Quality (on-device aesthetics model).
        let bestAesthetic = photos.compactMap(\.aesthetic).max()
        let quality = bestAesthetic.map { ($0 + 1) / 2 } ?? 0.5
        if let best = bestAesthetic, best > 0.4 { reasons.append(.beautiful) }

        // 7. Duration: a long outing is usually a real event.
        let hours = end.timeIntervalSince(start) / 3600
        if hours >= 2 { reasons.append(.longOuting(hours: hours)) }

        let raw = 0.25 * volume
            + 0.10 * intensity
            + 0.20 * favoriteSignal
            + 0.22 * novelty
            + 0.10 * peopleSignal
            + 0.13 * quality
        let score = (raw * 100).rounded()

        return Moment(
            id: photos.first!.id,
            photos: photos,
            start: start,
            end: end,
            center: center,
            score: score,
            reasons: Self.prioritise(reasons),
            heroID: Self.hero(of: photos).id
        )
    }

    /// The strongest, most specific reasons first.
    static func prioritise(_ reasons: [Reason]) -> [Reason] {
        func rank(_ r: Reason) -> Int {
            switch r {
            case .newPlace: return 0
            case .favorites: return 1
            case .people: return 2
            case .farFromHome: return 3
            case .burst: return 4
            case .beautiful: return 5
            case .longOuting: return 6
            }
        }
        return reasons.sorted { rank($0) < rank($1) }
    }

    /// The single photo that best represents a moment.
    static func hero(of photos: [PhotoSample]) -> PhotoSample {
        photos.max { a, b in heroScore(a) < heroScore(b) }!
    }

    static func heroScore(_ p: PhotoSample) -> Double {
        (p.isFavorite ? 2 : 0) + (p.aesthetic ?? 0) + (p.faceCount > 0 ? 0.3 : 0)
    }

    // MARK: - Week highlights

    func markWeekHighlights(_ days: inout [DayStory]) {
        let byWeek = Dictionary(grouping: days.indices) {
            calendar.dateInterval(of: .weekOfYear, for: days[$0].day)?.start ?? days[$0].day
        }
        for indices in byWeek.values {
            guard indices.count >= 2,
                  // Ties go to the more recent day, so the result is stable.
                  let best = indices.max(by: { (days[$0].score, days[$0].day) < (days[$1].score, days[$1].day) }) else { continue }
            days[best].isWeekHighlight = true
        }
    }
}

/// What Recall has learned about the places in a person's life.
struct PlaceMemory {
    /// cell -> set of days a photo was taken there
    private var visits: [String: Set<Date>] = [:]
    let home: GeoPoint?
    let distinctDays: Int
    static let minHomeDays = 3

    init(photos: [PhotoSample], calendar: Calendar) {
        var visits: [String: Set<Date>] = [:]
        var points: [String: [GeoPoint]] = [:]
        for p in photos {
            guard let loc = p.location else { continue }
            visits[loc.cell, default: []].insert(calendar.startOfDay(for: p.date))
            points[loc.cell, default: []].append(loc)
        }
        self.visits = visits
        self.distinctDays = Set(photos.map { calendar.startOfDay(for: $0.date) }).count

        // Home = the place you appear on the most distinct days (at least
        // `minHomeDays`, so a one-off trip is never mistaken for home). Ties are
        // broken by photo count, then by cell, so home never flips between
        // launches (Dictionary order is randomized per process).
        if let (cell, days) = visits.max(by: { a, b in
               (a.value.count, points[a.key]?.count ?? 0, b.key) < (b.value.count, points[b.key]?.count ?? 0, a.key)
           }),
           days.count >= Self.minHomeDays,
           let pts = points[cell] {
            home = GeoPoint(
                latitude: pts.map(\.latitude).reduce(0, +) / Double(pts.count),
                longitude: pts.map(\.longitude).reduce(0, +) / Double(pts.count)
            )
        } else {
            home = nil
        }
    }

    func daysSeen(_ point: GeoPoint) -> Int {
        visits[point.cell]?.count ?? 0
    }
}
