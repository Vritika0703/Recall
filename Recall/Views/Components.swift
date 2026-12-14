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
    var limit = 4

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(reasons.prefix(limit), id: \.self) { ReasonChip(reason: $0) }
        }
    }
}

/// Wraps its children onto new lines, so chips are never cut off.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for (index, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if !current.indices.isEmpty && current.width + spacing + size.width > width {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
            }
            current.width += (current.indices.isEmpty ? 0 : spacing) + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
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
