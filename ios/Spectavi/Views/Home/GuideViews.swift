import SwiftUI

/// Step-by-step help for each mode.
struct HowToView: View {
    private let sections: [(mode: Mode, steps: [String])] = [
        (.skyline, [
            "Stand somewhere with a view and hold the phone upright.",
            "Labels appear on buildings and ships. Red is under a mile away, yellow one to two, green two to three.",
            "Tap a label for details, or tap anywhere else to ask what's in that direction.",
            "If labels sit beside their buildings, tap Calibrate, pick a landmark you can see, centre it and tap Set.",
            "No server? Turn on Demo city in Settings to try it anywhere.",
        ]),
        (.room, [
            "Move the phone slowly for a moment so it can see the room.",
            "Tap any object: a sofa, a chair, a car. It gets a glowing 3D grid and its size.",
            "Step around it: the grid stays put. Wrap as many objects as you like.",
        ]),
        (.play, [
            "Pick a creature at the bottom.",
            "Tap a table or the floor to drop it in. Tap a creature to make it jump.",
            "Drag to move, pinch to resize, twist with two fingers to turn.",
        ]),
        (.stickers, [
            "Take or pick a photo of a person, a pet or an object.",
            "Spectavi cuts it out with a white sticker border.",
            "Tap the sticker, then tap a seat or the floor to place it life-size. Take a photo to keep it.",
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(sections.indices, id: \.self) { index in
                    let section = sections[index]
                    VStack(alignment: .leading, spacing: 12) {
                        Label(section.mode.title, systemImage: section.mode.icon)
                            .font(.title3.weight(.bold))
                        ForEach(Array(section.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(i + 1)")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 22, height: 22)
                                    .background(.white.opacity(0.2), in: Circle())
                                Text(step).font(.callout)
                            }
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(section.mode.gradient.opacity(0.85), in: RoundedRectangle(cornerRadius: 22))
                }
            }
            .padding(20)
        }
        .background(SpectaviBackground())
        .navigationTitle("How it works")
    }
}

/// What sets Spectavi apart from other AR and "what's that building" apps.
struct WhyView: View {
    private let points: [(icon: String, title: String, text: String)] = [
        ("globe.americas.fill", "Works almost anywhere",
         "Apple's precise visual positioning only covers some cities. Spectavi uses GPS, the compass and a one-tap landmark calibration instead, so it works from a condo window in Cebu or a backyard in Minnesota."),
        ("eye.fill", "Sees over rooftops",
         "It knows your floor and each building's height, and traces your line of sight through a 3D city model. From a balcony it names the tower behind the low roofs, not the roof in front."),
        ("ferry.fill", "Live ships, not just landmarks",
         "Ships come from live AIS position reports and glide along their course between updates, with the distance colours of a ship's range display."),
        ("cube.transparent.fill", "Measures objects with one camera",
         "Room mode combines on-device segmentation with ARKit's 3D tracking to box and measure real objects. No LiDAR needed."),
        ("lock.fill", "Private and open",
         "Camera frames and photos are processed on the phone. Map data comes from OpenStreetMap and Overture Maps, and the server is open source and self-hostable."),
        ("sparkles", "Fun for everyone",
         "The same 3D engine powers creatures for kids and photo stickers you can place in your room."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Most AR apps work only indoors, only in mapped cities, or only with special hardware. Spectavi is built to work anywhere, with any recent iPhone.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(points.indices, id: \.self) { index in
                    let point = points[index]
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: point.icon)
                            .font(.title3)
                            .foregroundStyle(Theme.cyan)
                            .frame(width: 44, height: 44)
                            .background(Theme.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(point.title).font(.headline)
                            Text(point.text).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(SpectaviBackground())
        .navigationTitle("Why Spectavi")
    }
}
