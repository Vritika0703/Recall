import SwiftUI

struct WelcomeView: View {
    @Environment(RecallModel.self) private var model
    @State private var requesting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Spacer()

            Image(systemName: "sparkles.rectangle.stack.fill")
                .font(.system(size: 52))
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 10) {
                Text("Recall")
                    .font(.system(size: 48, weight: .bold, design: .serif))
                Text("Your camera roll already knows which days mattered. Recall finds them and tells your story back to you.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 18) {
                PrivacyRow(symbol: "iphone", title: "Runs entirely on your iPhone",
                           detail: "Apple's on-device Vision models do the ranking. No servers.")
                PrivacyRow(symbol: "eye.slash.fill", title: "Photos never leave the phone",
                           detail: "Recall stores scores, not pixels, and never uploads anything.")
                PrivacyRow(symbol: "text.magnifyingglass", title: "Explains every choice",
                           detail: "Each memory shows why it was picked: new place, favorites, people.")
            }
            .padding(.top, 4)

            Spacer()

            Button {
                requesting = true
                Task { await model.requestAccessAndStart() }
            } label: {
                Text(requesting ? "Waiting for access…" : "Find my moments")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(requesting)
        }
        .padding(28)
    }
}

private struct PrivacyRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct ScanningView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Reading your camera roll…")
                .foregroundStyle(.secondary)
        }
    }
}

struct AccessDeniedView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Recall needs your photos", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Recall reads your library on this device only. Allow access in Settings to see your moments.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

struct EmptyLibraryView: View {
    @Environment(RecallModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label("No moments yet", systemImage: "camera")
        } description: {
            Text("Recall didn't find any photos from the last \(model.daysBack) days. Take a few and come back.")
        } actions: {
            Button("Check again") { Task { await model.refresh() } }
        }
    }
}
