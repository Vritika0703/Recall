import SwiftUI

struct MomentsTimelineView: View {
    @Environment(RecallModel.self) private var model
    @State private var filter: Filter = .highlights
    @State private var showingSettings = false

    enum Filter: String, CaseIterable, Identifiable {
        case highlights = "Highlights"
        case all = "Every day"
        var id: Self { self }
    }

    private var visible: [DayStory] {
        switch filter {
        case .all:
            return model.stories
        case .highlights:
            // Week highlights, any genuinely strong day, and the top third of
            // days overall, so a sparse library still gets a real story.
            let topCount = max(3, model.stories.count / 3)
            let top = Set(model.stories.sorted { $0.score > $1.score }.prefix(topCount).map(\.id))
            return model.stories.filter { $0.isWeekHighlight || $0.score >= 55 || top.contains($0.id) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    LazyVStack(spacing: 22) {
                        ForEach(visible) { story in
                            NavigationLink(value: story) {
                                DayCard(story: story)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Recall")
            .navigationDestination(for: DayStory.self) { DayDetailView(story: $0) }
            .refreshable { await model.refresh() }
            .toolbar {
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "lock.shield")
                }
                .accessibilityLabel("Privacy and settings")
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(model.stories.count) days · \(model.totalPhotos.formatted()) photos · 0 uploaded")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if model.isAnalyzing {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Understanding your photos on-device…", systemImage: "cpu")
                        .font(.footnote.weight(.medium))
                    ProgressView(value: model.analysisProgress)
                }
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }

            if model.isLimitedAccess {
                Label("Recall can only see the photos you selected.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct DayCard: View {
    @Environment(RecallModel.self) private var model
    let story: DayStory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                AssetImage(id: story.topMoment.heroID, pointSize: CGSize(width: 400, height: 240))
                    .frame(height: 240)
                    .frame(maxWidth: .infinity)

                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 4) {
                    if story.isWeekHighlight {
                        Label("Highlight of the week", systemImage: "star.fill")
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .foregroundStyle(.tint)
                    }
                    Text(story.day.dayTitle)
                        .font(.system(.title2, design: .serif).weight(.bold))
                    Text(model.title(for: story.topMoment))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .padding(16)
            }
            .overlay(alignment: .topTrailing) {
                ScoreRing(score: story.score)
                    .padding(6)
                    .background(.ultraThinMaterial, in: Circle())
                    .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            if !story.topMoment.reasons.isEmpty {
                ReasonRow(reasons: story.topMoment.reasons)
            }

            Text("\(story.moments.count) \(story.moments.count == 1 ? "moment" : "moments") · \(story.photoCount) \(story.photoCount == 1 ? "photo" : "photos")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}
