import Photos
import UIKit

/// Thin wrapper over PhotoKit. Reads metadata and downsampled images only;
/// Recall never writes to, uploads, or copies the user's photos.
final class PhotoLibrary {
    static let shared = PhotoLibrary()

    private let imageManager = PHCachingImageManager()
    private var assets: [String: PHAsset] = [:]

    var authorizationStatus: PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAccess() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    /// Metadata for every photo taken in the last `daysBack` days.
    func fetchSamples(daysBack: Int) -> [PhotoSample] {
        let options = PHFetchOptions()
        let since = Calendar.current.date(byAdding: .day, value: -daysBack, to: .now) ?? .distantPast
        options.predicate = NSPredicate(
            format: "mediaType == %d AND creationDate >= %@",
            PHAssetMediaType.image.rawValue, since as NSDate
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]

        let result = PHAsset.fetchAssets(with: options)
        var samples: [PhotoSample] = []
        samples.reserveCapacity(result.count)
        var assets: [String: PHAsset] = [:]

        result.enumerateObjects { asset, _, _ in
            guard let date = asset.creationDate else { return }
            assets[asset.localIdentifier] = asset
            samples.append(PhotoSample(
                id: asset.localIdentifier,
                date: date,
                location: asset.location.map {
                    GeoPoint(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                },
                isFavorite: asset.isFavorite,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot)
            ))
        }
        self.assets = assets
        return samples
    }

    /// A downsampled image for display or on-device analysis.
    func image(for id: String, pointSize: CGSize, scale: CGFloat = 3) async -> UIImage? {
        guard let asset = assets[id] ?? PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else {
            return nil
        }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat   // exactly one callback
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true       // download-only, for iCloud-optimised libraries
        let target = CGSize(width: pointSize.width * scale, height: pointSize.height * scale)

        return await withCheckedContinuation { continuation in
            imageManager.requestImage(for: asset, targetSize: target, contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }
}
