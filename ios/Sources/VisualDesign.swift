import SwiftUI

/// Original vector artwork: no downloaded posters, bitmap upscaling or animation loop.
struct CinemaArtwork: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                Canvas { context, size in
                    for index in 0..<11 {
                        var line = Path()
                        line.move(to: CGPoint(x: size.width * 0.47, y: size.height * 0.42))
                        line.addLine(to: CGPoint(x: size.width * CGFloat(index) / 10, y: size.height))
                        context.stroke(line, with: .color(.mint.opacity(0.09)), lineWidth: 1)
                    }
                }
                frame(colors: [.indigo, .purple], symbol: "sparkles", width: width * 0.29)
                    .rotationEffect(.degrees(-14)).offset(x: -width * 0.24, y: 7)
                frame(colors: [.teal, .cyan], symbol: "waveform", width: width * 0.29)
                    .rotationEffect(.degrees(13)).offset(x: width * 0.24, y: 5)
                frame(colors: [.mint, .teal], symbol: "play.fill", width: width * 0.32)
            }
        }.frame(height: 130).accessibilityHidden(true)
    }
    private func frame(colors: [Color], symbol: String, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 23, style: .continuous)
            .fill(reduceTransparency ? Color.teal : colors[0].opacity(0.24))
            .overlay {
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .stroke(LinearGradient(colors: [colors[0].opacity(0.9), colors[1].opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            }
            .overlay { Image(systemName: symbol).font(.system(size: 29, weight: .medium)).foregroundStyle(colors[0]) }
            .frame(width: width, height: 110)
    }
}

struct SurfaceCard: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(contrast == .increased ? 0.45 : 0.08), lineWidth: 1) }
    }
}
