import CoreLocation
import Foundation

/// Turns a moment's coordinates into a short place name ("Coney Island").
///
/// This is the one feature that uses the network: Apple's geocoder receives a
/// single coordinate (never a photo). Results are cached on-device by ~1 km
/// cell, so each area is looked up once. It can be switched off in Settings.
@MainActor
final class PlaceNamer {
    private let geocoder = CLGeocoder()
    private var cache: [String: String]
    private let key = "placeNames.v1"

    init() {
        cache = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    func cachedName(for point: GeoPoint) -> String? { cache[point.cell] }

    func name(for point: GeoPoint) async -> String? {
        if let hit = cache[point.cell] { return hit }
        let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
        guard let placemark = try? await geocoder.reverseGeocodeLocation(location).first else { return nil }
        let name = placemark.areasOfInterest?.first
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
