import Foundation

/// A geographic point. Kept independent of CoreLocation so the ranking engine
/// is pure Swift and can be unit-tested anywhere.
public struct GeoPoint: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Great-circle distance in meters (haversine).
    public func distance(to other: GeoPoint) -> Double {
        let r = 6_371_000.0
        let dLat = (other.latitude - latitude) * .pi / 180
        let dLon = (other.longitude - longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(latitude * .pi / 180) * cos(other.latitude * .pi / 180)
            * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * atan2(sqrt(a), sqrt(1 - a))
    }

    /// A ~1 km grid cell, used to recognise "the same place" across days.
    public var cell: String {
        String(format: "%.2f,%.2f", latitude, longitude)
    }
}

/// Everything Recall knows about one photo. Only metadata and on-device
/// analysis results are stored here: never pixels.
public struct PhotoSample: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let date: Date
    public var location: GeoPoint?
    public var isFavorite: Bool
    public var isScreenshot: Bool

    // Filled in by on-device Vision analysis (optional).
    /// Vision aesthetics score, roughly -1 (poor) ... 1 (great).
    public var aesthetic: Double?
    /// Vision flags receipts, documents, whiteboards etc. as "utility".
    public var isUtility: Bool
    public var faceCount: Int

    public init(
        id: String,
        date: Date,
        location: GeoPoint? = nil,
        isFavorite: Bool = false,
        isScreenshot: Bool = false,
        aesthetic: Double? = nil,
        isUtility: Bool = false,
        faceCount: Int = 0
    ) {
        self.id = id
        self.date = date
        self.location = location
        self.isFavorite = isFavorite
        self.isScreenshot = isScreenshot
        self.aesthetic = aesthetic
        self.isUtility = isUtility
        self.faceCount = faceCount
    }

    /// Screenshots and receipts are not memories.
    public var isNoise: Bool { isScreenshot || isUtility }
}

/// A human-readable explanation of why a moment was ranked highly.
/// Recall always shows its reasoning instead of acting like a black box.
public enum Reason: Hashable, Sendable {
    case newPlace
    case farFromHome(km: Double)
    case burst(count: Int, minutes: Int)
    case favorites(Int)
    case people(Int)
    case beautiful
    case longOuting(hours: Double)

    public var label: String {
        switch self {
        case .newPlace: return "New place"
        case .farFromHome(let km): return km >= 10 ? "\(Int(km.rounded())) km from home" : String(format: "%.1f km from home", km)
        case .burst(let count, let minutes): return "\(count) photos in \(max(minutes, 1)) min"
        case .favorites(let n): return n == 1 ? "You favorited it" : "\(n) favorites"
        case .people(let n): return n == 1 ? "With someone" : "With people"
        case .beautiful: return "Great shot"
        case .longOuting(let h): return String(format: "%.0f h outing", h)
        }
    }

    /// SF Symbol name for the UI.
    public var symbol: String {
        switch self {
        case .newPlace: return "sparkles"
        case .farFromHome: return "location.north.line"
        case .burst: return "bolt.fill"
        case .favorites: return "heart.fill"
        case .people: return "person.2.fill"
        case .beautiful: return "camera.aperture"
        case .longOuting: return "clock.fill"
        }
    }
}

/// A cluster of photos taken close together in time and space.
public struct Moment: Identifiable, Hashable, Sendable {
    public let id: String
    public let photos: [PhotoSample]
    public let start: Date
    public let end: Date
    public let center: GeoPoint?
    public var score: Double
    public var reasons: [Reason]
    public var heroID: String

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// One day of a person's life, with its moments ranked by significance.
public struct DayStory: Identifiable, Hashable, Sendable {
    public var id: Date { day }
    public let day: Date
    public let moments: [Moment]
    public let score: Double
    public var isWeekHighlight: Bool

    public var topMoment: Moment { moments[0] }
    public var photoCount: Int { moments.reduce(0) { $0 + $1.photos.count } }
}
