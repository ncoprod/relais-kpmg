import AppKit
import SwiftUI

// The Relais logo, from relais-brand (SVG, drawn by AppKit). The mark is an R that hands over the baton: the body in
// Fog Silver (or Gunmetal on a light canvas), the detached leg in Molten Orange. Files are in Contents/Resources/Brand.

enum BrandAsset {
    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func image(_ name: String) -> NSImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "Brand"),
              let image = NSImage(contentsOf: url) else { return nil }
        cache[name] = image
        return image
    }
}

/// "R relais", the horizontal lockup. Falls back to the word in Funnel Display when the bundle has no assets.
struct RelaisLockup: View {
    var height: CGFloat = 20
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let image = BrandAsset.image(scheme == .dark ? "lockup-fog" : "lockup-gunmetal") {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .frame(height: height)
                .accessibilityLabel("Relais")
        } else {
            Text("relais").font(RelaisType.head(height, .bold)).foregroundStyle(RelaisColor.ink)
        }
    }
}

/// The R alone. `passing` animates the hand-off: the baton slides out along its 45° diagonal and back to the gap,
/// on the brand's hand-off curve; a plain fade under Reduce Motion.
struct RelaisMark: View {
    var size: CGFloat = 16
    var passing = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var out = false

    var body: some View {
        let body = BrandAsset.image(scheme == .dark ? "mark-body-fog" : "mark-body-gunmetal")
        let baton = BrandAsset.image("mark-baton")
        ZStack {
            if let body, let baton {
                Image(nsImage: body).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                Image(nsImage: baton).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .offset(x: out && !reduce ? size * 0.16 : 0, y: out && !reduce ? size * 0.16 : 0)
                    .opacity(out ? (reduce ? 0.35 : 0.25) : 1)
            } else {
                Text("R").font(RelaisType.head(size, .bold)).foregroundStyle(RelaisColor.accent)
            }
        }
        .frame(width: size * 0.95, height: size)
        .onAppear { if passing { loop() } }
        .onChange(of: passing) { if passing { loop() } else { out = false } }
        .accessibilityHidden(true)
    }

    private func loop() {
        withAnimation(RelaisMotion.handoff.delay(0.1).repeatForever(autoreverses: true)) { out = true }
    }
}

/// Ten segments slanted at −30°, the brand's confidence gauge.
struct SlantedSegment: Shape {
    func path(in r: CGRect) -> Path {
        let skew = r.height * tan(.pi / 6)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + skew, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - skew, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
