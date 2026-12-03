import SpectaviKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isTesting = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    TextField("192.168.1.20:3000", text: $model.serverAddress)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        isTesting = true
                        Task {
                            await model.testConnection()
                            isTesting = false
                        }
                    } label: {
                        HStack {
                            Text("Test connection")
                            Spacer()
                            connectionBadge
                        }
                    }
                    .disabled(isTesting)
                } header: {
                    Text("Server")
                } footer: {
                    Text("Your Mac's address on this Wi-Fi, a Tailscale address, or an https tunnel URL. See ios/README.md.")
                }

                Section {
                    Stepper("Floor \(model.floor)", value: $model.floor, in: 1...120)
                } header: {
                    Text("Where you're standing")
                } footer: {
                    Text("Eye height is about \(Int(model.eyeHeightM.rounded())) m. From high up you can see over low roofs to the buildings behind them.")
                }

                Section("Show") {
                    Toggle("Buildings", systemImage: "building.2.fill", isOn: $model.showBuildings)
                    Toggle("Ships", systemImage: "ferry.fill", isOn: $model.showShips)
                }

                Section("Data") {
                    Text("Buildings © OpenStreetMap contributors and Overture Maps Foundation (ODbL). Ships from Open Waters AIS.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    @ViewBuilder private var connectionBadge: some View {
        if isTesting {
            ProgressView()
        } else {
            switch model.connection {
            case .unknown: EmptyView()
            case .ok: Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let message): Text(message).font(.caption).foregroundStyle(.red).lineLimit(2)
            }
        }
    }
}
