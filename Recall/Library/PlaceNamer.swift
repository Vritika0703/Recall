import CoreLocation
import Foundation

/// Turns a moment's coordinates into a short place name ("Central Park").
///
/// This is the one feature that uses the network: Apple's geocoder receives a
/// single coordinate (never a photo). Results are cached on-device by ~1 km
/// cell, so each area is looked up once. It can be switched off in Settings.
@MainActor
final class PlaceNamer {
    private let geocoder = CLGeocoder()
    private var cache: [String: String]
    private let key = "placeNames.v3"

    init() {
        cache = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    func cachedName(for point: GeoPoint) -> String? { cache[point.cell] }

    func name(for point: GeoPoint) async -> String? {
        if let hit = cache[point.cell] { return hit }
        let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
        guard let placemark = try? await geocoder.reverseGeocodeLocation(location).first else { return nil }
        // A named place you're actually *in* ("Central Park", "New York
        // University") reads best. Apple also lists broad containers like
        // "Long Island" as areas of interest; those never match the
        // placemark's own name, so they fall through to the borough/district.
        let insideNamedPlace = placemark.areasOfInterest?.first { $0 == placemark.name }
        let name = insideNamedPlace
            ?? placemark.subLocality
            ?? placemark.locality
            ?? placemark.name
        if let name {
            cache[point.cell] = name
            UserDefaults.standard.set(cache, forKey: key)
        }
        return name
    }
}
