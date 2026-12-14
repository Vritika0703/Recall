import SwiftUI

struct DayDetailView: View {
    @Environment(RecallModel.self) private var model
    let story: DayStory
    @State private var viewing: PhotoSample?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                AssetImage(id: story.topMoment.heroID, pointSize: CGSize(width: 430, height: 360))
                    .frame(height: 360)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .onTapGesture { viewing = story.topMoment.photos.first { $0.id == story.topMoment.heroID } }

                ForEach(Array(story.moments.enumerated()), id: \.element.id) { rank, moment in
                    MomentSection(rank: rank + 1, moment: moment) { viewing = $0 }
                }
            }
            .padding()
        }
        .navigationTitle(story.day.dayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $viewing) { photo in
            PhotoViewer(photo: photo)
        }
    }
}

private struct MomentSection: View {
    @Environment(RecallModel.self) private var model
    let rank: Int
    let moment: Moment
    let onSelect: (PhotoSample) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)
    private let maxShown = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text("#\(rank)")
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(rank == 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title(for: moment))
                        .font(.headline)
                    Text(timeRange)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ScoreRing(score: moment.score, size: 36)
            }

            if !moment.reasons.isEmpty {
                ReasonRow(reasons: moment.reasons)
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(moment.photos.prefix(maxShown).enumerated()), id: \.element.id) { index, photo in
                    AssetImage(id: photo.id, pointSize: CGSize(width: 130, height: 130))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            if index == maxShown - 1 && moment.photos.count > maxShown {
                                Color.black.opacity(0.55)
                                    .overlay(Text("+\(moment.photos.count - maxShown + 1)").font(.headline))
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if photo.isFavorite {
                                Image(systemName: "heart.fill")
                                    .font(.caption2)
                                    .padding(5)
                                    .foregroundStyle(.white)
                                    .shadow(radius: 2)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .onTapGesture { onSelect(photo) }
                }
            }
        }
        .task { await model.placeName(for: moment) }
    }

    private var timeRange: String {
        let count = "\(moment.photos.count) \(moment.photos.count == 1 ? "photo" : "photos")"
        if moment.duration < 60 { return "\(moment.start.clock) · \(count)" }
        return "\(moment.start.clock) – \(moment.end.clock) · \(count)"
    }
}

private struct PhotoViewer: View {
    let photo: PhotoSample
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AssetImage(id: photo.id, pointSize: CGSize(width: 430, height: 700), fit: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .navigationTitle(photo.date.formatted(date: .abbreviated, time: .shortened))
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
