import SwiftUI

/// Displays a photo from the library by its local identifier.
struct AssetImage: View {
    let id: String
    var pointSize = CGSize(width: 400, height: 400)
    var fit = false

    @State private var image: UIImage?

    var body: some View {
        Rectangle()
            .fill(fit ? Color.clear : Color.secondary.opacity(0.15))
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fit ? .fit : .fill)
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: id) {
                let loaded = await PhotoLibrary.shared.image(for: id, pointSize: pointSize)
                withAnimation(.easeOut(duration: 0.25)) { image = loaded }
            }
    }
}

struct ReasonChip: View {
    let reason: Reason

    var body: some View {
        Label(reason.label, systemImage: reason.symbol)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.tint.opacity(0.16), in: Capsule())
            .foregroundStyle(.tint)
    }
}

struct ReasonRow: View {
    let reasons: [Reason]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(reasons, id: \.self) { ReasonChip(reason: $0) }
            }
        }
    }
}

/// A ring showing a 0–100 significance score.
struct ScoreRing: View {
    let score: Double
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: max(0.02, min(score, 100) / 100))
                .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(score))")
                .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Significance \(Int(score)) out of 100")
    }
}

extension Date {
    var dayTitle: String {
        if Calendar.current.isDateInToday(self) { return "Today" }
        if Calendar.current.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    var clock: String { formatted(date: .omitted, time: .shortened) }
}
