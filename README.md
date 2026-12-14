# Recall

**A private, on-device memory layer for your camera roll.**

Most people take thousands of photos a year and look back at almost none of them. Recall reads your library *on your iPhone*, works out which moments actually mattered each day, and gives them back to you as a story, with a plain-English reason for every pick. Raw photos never leave the device.

> Demo video: _coming soon_

## What it does

- **Finds moments, not photos.** Clusters your camera roll into moments by time gaps and movement (a new moment starts after 90 minutes or about 1.2 km).
- **Ranks what mattered.** Scores each moment 0 to 100 from signals that people actually leave behind (see below), then rolls moments up into days and picks one **highlight per week**.
- **Explains itself.** Every memory shows why it was chosen: *New place*, *2 favorites*, *With people*, *17 km from home*, *14 photos in 20 min*.
- **Learns your places.** It infers "home" as the place you appear on the most distinct days, which lets it tell when you're somewhere new.
- **Ignores noise.** It drops screenshots, and Apple's on-device aesthetics model flags receipts, documents and whiteboards as "utility" so they are dropped too.

## Ranking signals

| Signal | Source | Weight |
|---|---|---|
| Volume (log-scaled photo count) | PhotoKit metadata | 25% |
| Novelty: distance from home, first visit | GPS + learned places | 22% |
| Favorites | PhotoKit `isFavorite` | 20% |
| Image quality | Vision `CalculateImageAestheticsScoresRequest` | 13% |
| Burst intensity | timestamps | 10% |
| People present | Vision `DetectFaceRectanglesRequest` | 10% |

The weights are hand-tuned and live in [`MomentEngine.swift`](Recall/Core/MomentEngine.swift). Each signal is recorded as a `Reason`, so the UI never shows a score without its explanation.

## Privacy by design

| | |
|---|---|
| Photo pixels uploaded | **Never** |
| ML inference | Apple Vision, on-device, on 360 px thumbnails |
| What's stored | A small JSON index of scores (no images), file-protected and excluded from backups |
| Network use | Optional: one coordinate per place to Apple's geocoder for names like "Central Park". You can turn it off in Settings to make Recall fully offline |
| Delete | One tap removes the whole index |

## Architecture

```
Recall/
├── Core/                 Pure Swift ranking engine, no iOS dependencies, unit-tested
│   ├── Models.swift          PhotoSample, Moment, DayStory, Reason
│   └── MomentEngine.swift    clustering → place memory → scoring → day stories
├── Library/              Device integrations
│   ├── PhotoLibrary.swift    PhotoKit: metadata + downsampled images
│   ├── VisionAnalyzer.swift  aesthetics, utility and face detection + on-device cache
│   └── PlaceNamer.swift      cached reverse geocoding (optional)
├── RecallModel.swift     Three-pass pipeline (Observable)
└── Views/                SwiftUI: onboarding, timeline, day detail, privacy settings
```

**A progressive, three-pass pipeline** keeps the app responsive on libraries with thousands of photos:

1. **Metadata pass (instant):** cluster and rank using only timestamps, GPS and favorites. The timeline appears right away.
2. **Vision pass (background):** run on-device models on up to 6 representative photos per moment (favorites first, then evenly spaced), not every burst shot. Results are cached, so each photo is analyzed only once, ever. The ranking refreshes as the analysis comes in.
3. **Place pass:** name the top moment of each day.

## Running it

Requires Xcode 16+ and iOS 18+.

```bash
open Recall.xcodeproj
```

Select your team under *Signing & Capabilities*. A free Apple ID works for running on your own iPhone. Then run. The app is most interesting on a real device with a real camera roll.

### Tests

The ranking engine is a plain Swift package, so its tests run without a simulator:

```bash
swift test
```

## Roadmap

- Image embeddings (`VNGenerateImageFeaturePrintRequest`) to collapse near-duplicates and pick the best shot
- "On this day" resurfacing and weekly recap notifications
- Learning your preferences from which memories you open and favorite
- A Core ML model trained on those preferences, fine-tuned on-device
