import SwiftUI

struct SettingsView: View {
    @Environment(RecallModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("placeNamesEnabled") private var placeNamesEnabled = true
    @AppStorage("daysBack") private var daysBack = 90
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Photos read", value: model.totalPhotos.formatted())
                    LabeledContent("Analyzed on-device", value: model.indexedPhotos.formatted())
                    LabeledContent("Photos uploaded", value: "0")
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Recall runs Apple's Vision models on small thumbnails on this iPhone and stores only scores. Pixels never leave the device.")
                }

                Section {
                    Toggle("Name places", isOn: $placeNamesEnabled)
                } footer: {
                    Text("Sends a single coordinate (never a photo) to Apple's geocoder to show names like “Central Park”. Turn off to keep Recall fully offline.")
                }

                Section("Look back") {
                    Picker("Range", selection: $daysBack) {
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                        Text("1 year").tag(365)
                    }
                }

                Section {
                    Button("Delete on-device index", role: .destructive) { confirmClear = true }
                } footer: {
                    Text("Removes every score Recall has computed. Your photos are not touched.")
                }
            }
            .navigationTitle("Privacy & Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                        Task { await model.refresh() }
                    }
                }
            }
            .confirmationDialog("Delete Recall's on-device index?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete index", role: .destructive) {
                    dismiss()
                    Task { await model.clearIndex() }
                }
            }
        }
    }
}
