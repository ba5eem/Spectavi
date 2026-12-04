import SwiftUI

/// Four pages on first launch: what Spectavi does, then each way to use it.
struct OnboardingView: View {
    let onFinish: () -> Void
    @State private var page = 0

    private let pages: [(icon: String, gradient: LinearGradient, title: String, text: String)] = [
        ("scope", Theme.skyline, "Point. Tap. Know.",
         "Hold up your phone and Spectavi labels the buildings and ships around you, coloured by distance: red under a mile, yellow to two, green to three."),
        ("sofa.fill", Theme.room, "Measure the real world",
         "Tap a sofa, a car, a table. Spectavi finds its outline and wraps it in a 3D grid with its size, using only the camera."),
        ("teddybear.fill", Theme.play, "Play and create",
         "Drop friendly creatures on the floor for the kids, or cut a friend out of a photo and sit them on your couch."),
        ("lock.shield.fill", LinearGradient(colors: [Theme.deep, Theme.ink], startPoint: .top, endPoint: .bottom), "Private by design",
         "Spectavi uses your camera and location only while you're using it. Photos and camera frames are processed on your phone and never uploaded."),
    ]

    var body: some View {
        ZStack {
            SpectaviBackground()
            VStack(spacing: 24) {
                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { i in
                        VStack(spacing: 28) {
                            Spacer()
                            ZStack {
                                Circle().fill(pages[i].gradient).frame(width: 180, height: 180)
                                    .shadow(color: Theme.cyan.opacity(0.3), radius: 30)
                                if i == 0 {
                                    RangeRings().frame(width: 120, height: 120)
                                } else {
                                    Image(systemName: pages[i].icon).font(.system(size: 72)).foregroundStyle(.white)
                                }
                            }
                            VStack(spacing: 12) {
                                Text(pages[i].title).font(.title.weight(.bold)).multilineTextAlignment(.center)
                                Text(pages[i].text).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                            .padding(.horizontal, 32)
                            Spacer()
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))

                Button {
                    if page < pages.count - 1 {
                        withAnimation { page += 1 }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(page < pages.count - 1 ? "Continue" : "Get started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 24)

                Button("Skip", action: onFinish)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .opacity(page < pages.count - 1 ? 1 : 0)
            }
            .padding(.bottom, 16)
        }
    }
}
