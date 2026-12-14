import Foundation
import Testing
@testable import RecallCore

private let home = GeoPoint(latitude: 40.7295, longitude: -73.9965)      // Washington Sq
private let dumbo = GeoPoint(latitude: 40.7033, longitude: -73.9881)     // ~3 km away
private let coney = GeoPoint(latitude: 40.5749, longitude: -73.9859)     // ~17 km away

private var utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()

private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func photos(_ n: Int, day: Int, hour: Int, at place: GeoPoint, every minutes: Int = 2,
                    favorite: Int = 0, prefix: String) -> [PhotoSample] {
    (0..<n).map { i in
        PhotoSample(id: "\(prefix)-\(i)", date: at(day, hour, i * minutes), location: place, isFavorite: i < favorite)
    }
}

private let engine = MomentEngine(calendar: utc)

@Test func screenshotsAndReceiptsAreIgnored() {
    let noise = [
        PhotoSample(id: "s", date: at(1, 9), isScreenshot: true),
        PhotoSample(id: "r", date: at(1, 10), isUtility: true),
    ]
    #expect(engine.stories(from: noise).isEmpty)
}

@Test func longGapsSplitMoments() {
    let morning = photos(3, day: 1, hour: 9, at: home, prefix: "a")
    let evening = photos(3, day: 1, hour: 19, at: home, prefix: "b")
    #expect(engine.cluster(morning + evening).count == 2)
}

@Test func movingAcrossTownSplitsMoments() {
    let a = photos(3, day: 1, hour: 14, at: home, prefix: "a")
    let b = photos(3, day: 1, hour: 14, at: dumbo, prefix: "b").map {
        PhotoSample(id: $0.id, date: $0.date.addingTimeInterval(20 * 60), location: dumbo)
    }
    #expect(engine.cluster(a + b).count == 2)
}

@Test func homeIsThePlaceSeenOnMostDays() {
    var all: [PhotoSample] = []
    for d in 1...5 { all += photos(2, day: d, hour: 8, at: home, prefix: "h\(d)") }
    all += photos(2, day: 3, hour: 15, at: coney, prefix: "c")
    let memory = PlaceMemory(photos: all, calendar: utc)
    #expect(memory.home!.distance(to: home) < 100)
}

@Test func aTripToANewPlaceBeatsAnOrdinaryDayAtHome() {
    var all: [PhotoSample] = []
    for d in 1...6 { all += photos(4, day: d, hour: 8, at: home, prefix: "h\(d)") }
    all += photos(14, day: 6, hour: 15, at: coney, every: 3, favorite: 2, prefix: "beach")

    let stories = engine.stories(from: all)
    let best = stories.max { $0.score < $1.score }!
    #expect(utc.component(.day, from: best.day) == 6)
    #expect(best.topMoment.reasons.contains(.newPlace))
    #expect(best.topMoment.reasons.contains(.favorites(2)))
    #expect(best.topMoment.reasons.contains { if case .farFromHome = $0 { true } else { false } })
}

@Test func heroPrefersFavoritesThenAesthetics() {
    let ps = [
        PhotoSample(id: "plain", date: at(1, 9), aesthetic: 0.1),
        PhotoSample(id: "pretty", date: at(1, 9, 1), aesthetic: 0.8),
        PhotoSample(id: "fav", date: at(1, 9, 2), isFavorite: true, aesthetic: -0.2),
    ]
    #expect(MomentEngine.hero(of: ps).id == "fav")
    #expect(MomentEngine.hero(of: Array(ps.prefix(2))).id == "pretty")
}

@Test func eachBusyWeekGetsOneHighlight() {
    var all: [PhotoSample] = []
    for d in 7...12 { all += photos(d == 10 ? 20 : 3, day: d, hour: 12, at: home, prefix: "d\(d)") }
    let stories = engine.stories(from: all)
    let highlights = stories.filter(\.isWeekHighlight)
    #expect(highlights.count == 1)
    #expect(utc.component(.day, from: highlights[0].day) == 10)
}

@Test func storiesAreNewestFirst() {
    let all = photos(2, day: 1, hour: 9, at: home, prefix: "a") + photos(2, day: 4, hour: 9, at: home, prefix: "b")
    let days = engine.stories(from: all).map { utc.component(.day, from: $0.day) }
    #expect(days == [4, 1])
}

@Test func homeTieIsBrokenByPhotoCountNotHashOrder() {
    // Home and campus each appear on 3 days; home has more photos, so it must
    // win every time, regardless of Dictionary iteration order.
    var all: [PhotoSample] = []
    for d in 1...3 { all += photos(3, day: d, hour: 8, at: home, prefix: "h\(d)") }
    for d in 4...6 { all += photos(1, day: d, hour: 8, at: dumbo, prefix: "c\(d)") }
    for _ in 0..<20 {
        let memory = PlaceMemory(photos: all.shuffled(), calendar: utc)
        #expect(memory.home!.distance(to: home) < 100)
    }
}

@Test func noHomeIsInferredFromOneOffTrips() {
    // Every place visited once: nothing is "home", so nothing is "far from home".
    let all = photos(4, day: 1, hour: 14, at: coney, prefix: "a")
        + photos(3, day: 5, hour: 19, at: dumbo, prefix: "b")
        + photos(2, day: 9, hour: 10, at: home, prefix: "c")
    #expect(PlaceMemory(photos: all, calendar: utc).home == nil)
    let reasons = engine.stories(from: all).flatMap { $0.moments.flatMap(\.reasons) }
    #expect(!reasons.contains { if case .farFromHome = $0 { true } else { false } })
}
