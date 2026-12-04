import SpectaviKit
import SwiftUI

/// What the server thinks the user tapped: best guess first, alternatives below.
struct TapResultSheet: View {
    @Environment(AppModel.self) private var model
    let tap: AppModel.TapResult

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("What's there")
                .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.fraction(0.4), .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.4)))
    }

    @ViewBuilder private var content: some View {
        // Read the live result: the sheet opens while the request is in flight.
        let current = model.tap?.id == tap.id ? model.tap! : tap
        if let error = current.error {
            ContentUnavailableView("Couldn't identify", systemImage: "wifi.exclamationmark", description: Text(error))
        } else if let response = current.response {
            if response.isEmpty {
                ContentUnavailableView(
                    "Nothing found that way", systemImage: "questionmark.circle",
                    description: Text("There may be no map data there yet, or the compass is off. Try calibrating on a landmark you know."))
            } else {
                List {
                    if !response.buildings.isEmpty {
                        Section {
                            ForEach(response.buildings) { b in BuildingHitRow(tap: current, building: b) }
                        } header: {
                            Text("Buildings")
                        } footer: {
                            Text("Tap a building to outline it. If it's the one you meant, swipe left to calibrate on it and line up every label.")
                        }
                    }
                    if !response.ships.isEmpty {
                        Section("Ships") {
                            ForEach(response.ships) { s in
                                DetailRow(band: s.band, symbol: "ferry.fill", title: s.displayName,
                                          subtitle: shipSummary(category: s.category, sog: s.sogKnots, destination: s.destination),
                                          distanceM: s.distanceM, confidence: s.confidence)
                            }
                        }
                    }
                }
            }
        } else {
            ProgressView("Looking…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct BuildingHitRow: View {
    @Environment(AppModel.self) private var model
    let tap: AppModel.TapResult
    let building: BuildingHit

    var body: some View {
        DetailRow(band: building.band, symbol: "building.2.fill", title: building.displayName,
                  subtitle: buildingSummary(heightM: building.heightM, levels: building.levels, source: building.source),
                  distanceM: building.distanceM, confidence: building.confidence)
            .contentShape(Rectangle())
            .onTapGesture { model.highlightBuilding(id: building.id) }
            .listRowBackground(model.highlight?.buildingId == building.id ? Color.cyan.opacity(0.15) : nil)
            .swipeActions {
                Button("Calibrate") { Task { await model.calibrate(from: tap, building: building) } }
                    .tint(.green)
            }
            .contextMenu {
                Button("This is it: calibrate on it", systemImage: "scope") {
                    Task { await model.calibrate(from: tap, building: building) }
                }
            }
    }
}

/// Details for a marker the user tapped.
struct MarkerDetailSheet: View {
    @Environment(AppModel.self) private var model
    let marker: Marker

    var body: some View {
        NavigationStack {
            List {
                switch marker.kind {
                case .building(let b):
                    Section {
                        LabeledContent("Distance", value: DistanceFormat.short(marker.distanceM))
                        LabeledContent("Direction", value: "\(b.bearingDeg.compassPoint) (\(Int(b.bearingDeg))°)")
                        if let levels = b.levels { LabeledContent("Floors", value: "\(levels)") }
                        if let h = b.heightM { LabeledContent("Height", value: "\(Int(h)) m") }
                    }
                    Section {
                        Button("Calibrate on this building", systemImage: "scope") { model.beginCalibration(on: b) }
                    } footer: {
                        Text("Use this if you can see it clearly. You'll center it in the crosshair to line up every label.")
                    }
                case .ship(let s):
                    Section {
                        LabeledContent("Type", value: s.category)
                        LabeledContent("Distance", value: DistanceFormat.short(marker.distanceM))
                        if let sog = s.sogKnots { LabeledContent("Speed", value: String(format: "%.1f kn", sog)) }
                        if let cog = s.cogDeg { LabeledContent("Course", value: "\(cog.compassPoint) (\(Int(cog))°)") }
                        if let d = s.destination { LabeledContent("Destination", value: d) }
                        LabeledContent("MMSI", value: String(s.mmsi))
                        LabeledContent("Last report", value: "\(s.ageSeconds / 60) min ago")
                    } footer: {
                        Text("Live AIS position from Open Waters, moved along its course since the last report.")
                    }
                }
            }
            .navigationTitle(marker.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.fraction(0.4), .medium])
        .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.4)))
    }
}

/// Pick a landmark you can see, then aim at it.
struct LandmarkPicker: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if model.calibration != nil {
                    Section {
                        Button("Reset calibration", systemImage: "arrow.counterclockwise", role: .destructive) {
                            model.resetCalibration()
                            model.isPickingLandmark = false
                        }
                    }
                }
                Section {
                    ForEach(landmarks) { b in
                        Button { model.beginCalibration(on: b) } label: {
                            DetailRow(band: b.band, symbol: "building.2.fill", title: b.displayName,
                                      subtitle: "\(b.bearingDeg.compassPoint) of you", distanceM: b.distanceM)
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Landmarks near you")
                } footer: {
                    Text("Phone compasses are often off by 5 to 15 degrees. Pick a building you can see and are sure of; Spectavi measures the difference and corrects every label.")
                }
            }
            .overlay {
                if model.nearby.buildings.isEmpty {
                    ContentUnavailableView("No landmarks yet", systemImage: "building.2",
                                           description: Text("They appear once your location is known and the server has map data for this area."))
                }
            }
            .searchable(text: $search)
            .navigationTitle("Calibrate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { model.isPickingLandmark = false } }
        }
    }

    private var landmarks: [NearbyBuilding] {
        model.nearby.buildings
            .filter { search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search) }
            .sorted { $0.distanceM < $1.distanceM }
    }
}

struct DetailRow: View {
    let band: DistanceBand
    let symbol: String
    let title: String
    let subtitle: String?
    let distanceM: Double
    var confidence: Double?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(band.color).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(DistanceFormat.short(distanceM)).font(.callout.monospacedDigit())
                if let confidence {
                    Text("\(Int((confidence * 100).rounded()))%").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private func buildingSummary(heightM: Double?, levels: Int?, source: String?) -> String? {
    var parts: [String] = []
    if let levels { parts.append("\(levels) floors") } else if let h = heightM { parts.append("\(Int(h)) m tall") }
    if let source { parts.append(source) }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
}

private func shipSummary(category: String, sog: Double?, destination: String?) -> String {
    var parts = [category]
    if let sog, sog > 0.3 { parts.append(String(format: "%.0f kn", sog)) }
    if let destination { parts.append("to \(destination)") }
    return parts.joined(separator: " · ")
}
