import SwiftUI

/// Colours and shared chrome, so every screen looks like one app.
enum Theme {
    static let cyan = Color(red: 0.35, green: 0.9, blue: 1.0)
    static let ink = Color(red: 0.03, green: 0.06, blue: 0.13)
    static let deep = Color(red: 0.05, green: 0.12, blue: 0.24)

    static let skyline = LinearGradient(colors: [Color(red: 0.11, green: 0.36, blue: 0.85), Color(red: 0.05, green: 0.16, blue: 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let room = LinearGradient(colors: [Color(red: 0.07, green: 0.65, blue: 0.75), Color(red: 0.03, green: 0.3, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let play = LinearGradient(colors: [Color(red: 1.0, green: 0.55, blue: 0.25), Color(red: 0.85, green: 0.2, blue: 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let stickers = LinearGradient(colors: [Color(red: 0.62, green: 0.38, blue: 1.0), Color(red: 0.32, green: 0.16, blue: 0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Deep-sea gradient with soft range rings, behind the home and guide screens.
struct SpectaviBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.ink, Theme.deep], startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                let size = max(geo.size.width, geo.size.height)
                ForEach(0..<4) { i in
                    Circle()
                        .stroke(Theme.cyan.opacity(0.06 - Double(i) * 0.012), lineWidth: 1)
                        .frame(width: size * (0.5 + Double(i) * 0.35))
                        .position(x: geo.size.width * 0.85, y: geo.size.height * 0.12)
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Round translucent close button used on every full-screen mode.
struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .frame(width: 36, height: 36)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("Close")
    }
}

/// Short instruction shown at the top of an AR mode.
struct HintBanner: View {
    let text: String
    var icon: String = "hand.tap.fill"

    var body: some View {
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}
