import SwiftUI

enum Mode: String, Identifiable, CaseIterable {
    case skyline, room, play, stickers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skyline: "Skyline"
        case .room: "Room"
        case .play: "Play"
        case .stickers: "Stickers"
        }
    }

    var subtitle: String {
        switch self {
        case .skyline: "Name the buildings and ships you can see"
        case .room: "Wrap any object in a measured 3D grid"
        case .play: "Bring friendly creatures into your room"
        case .stickers: "Cut someone out of a photo and place them anywhere"
        }
    }

    var icon: String {
        switch self {
        case .skyline: "building.2.fill"
        case .room: "sofa.fill"
        case .play: "teddybear.fill"
        case .stickers: "person.crop.rectangle.stack.fill"
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .skyline: Theme.skyline
        case .room: Theme.room
        case .play: Theme.play
        case .stickers: Theme.stickers
        }
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var mode: Mode?
    @State private var isShowingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header

                    Button { mode = .skyline } label: { FeaturedCard(mode: .skyline) }
                        .buttonStyle(PressableStyle())

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach([Mode.room, .play, .stickers]) { m in
                            Button { mode = m } label: { ModeCard(mode: m) }
                                .buttonStyle(PressableStyle())
                        }
                        NavigationLink { WhyView() } label: { WhyCard() }
                            .buttonStyle(PressableStyle())
                    }

                    VStack(spacing: 0) {
                        NavigationLink { HowToView() } label: { HomeRow(icon: "book.fill", title: "How it works", detail: "A one-minute guide to each mode") }
                        Divider().padding(.leading, 56)
                        Button { isShowingSettings = true } label: { HomeRow(icon: "gearshape.fill", title: "Settings", detail: "Server, demo city, floor, layers") }
                    }
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))

                    Text("Everything you point at is worked out from free, open map data and on-device vision. Photos never leave your phone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(20)
            }
            .background(SpectaviBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(item: $mode) { mode in
            switch mode {
            case .skyline: SkylineView()
            case .room: RoomView()
            case .play: PlayView()
            case .stickers: StickerStudioView()
            }
        }
        .sheet(isPresented: $isShowingSettings) { SettingsView() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            RangeRings().frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text("Spectavi").font(.largeTitle.weight(.bold))
                Text("Point. Tap. Know what you're looking at.").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .overlay(alignment: .topTrailing) { statusChip }
    }

    @ViewBuilder private var statusChip: some View {
        let (text, color): (String, Color) = model.demoMode
            ? ("Demo city", Theme.cyan)
            : model.connection == .ok ? ("Live", .green) : ("Server not connected", .orange)
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color)
            .offset(y: -6)
    }
}

/// The app's mark: three distance rings, gently pulsing.
struct RangeRings: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            ForEach(Array([DistanceColors.green, DistanceColors.yellow, DistanceColors.red].enumerated()), id: \.offset) { i, color in
                Circle()
                    .stroke(color, lineWidth: 3)
                    .scaleEffect(1 - CGFloat(i) * 0.3)
                    .scaleEffect(pulse ? 1.04 : 0.96)
                    .animation(.easeInOut(duration: 1.6).repeatForever().delay(Double(i) * 0.2), value: pulse)
            }
            Circle().fill(.white).frame(width: 7, height: 7)
        }
        .onAppear { pulse = true }
    }
}

enum DistanceColors {
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.04)
    static let green = Color(red: 0.2, green: 0.84, blue: 0.29)
}

private struct FeaturedCard: View {
    let mode: Mode

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            mode.gradient
            // A suggestion of a skyline with labels.
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let heights: [CGFloat] = [0.35, 0.55, 0.42, 0.75, 0.5, 0.62, 0.38, 0.48]
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(heights.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(.white.opacity(i == 3 ? 0.35 : 0.14))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(i == 3 ? Theme.cyan : .clear, lineWidth: 2))
                            .frame(height: h * heights[i])
                    }
                }
                .frame(width: w * 0.62, height: h, alignment: .bottom)
                .position(x: w * 0.66, y: h / 2 + 8)
                Text("Harbour Tower · 0.4 mi")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                    .position(x: w * 0.66, y: h * 0.14)
            }
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: mode.icon).font(.title2)
                Text(mode.title).font(.title2.weight(.bold))
                Text(mode.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: 170, alignment: .leading)
            }
            .padding(18)
        }
        .foregroundStyle(.white)
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

private struct ModeCard: View {
    let mode: Mode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: mode.icon).font(.title2)
            Spacer(minLength: 0)
            Text(mode.title).font(.headline)
            Text(mode.subtitle).font(.caption).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .background(mode.gradient, in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct WhyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "sparkles").font(.title2).foregroundStyle(Theme.cyan)
            Spacer(minLength: 0)
            Text("Why Spectavi").font(.headline)
            Text("What makes it different").font(.caption).foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.cyan.opacity(0.4), lineWidth: 1))
    }
}

private struct HomeRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).frame(width: 28).foregroundStyle(Theme.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

/// Cards shrink slightly while pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
