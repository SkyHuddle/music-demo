import SwiftUI
import UIKit

/// What to draw for a song: the Data API thumbnail if there is one, else a procedural cover.
struct ArtworkSource: Hashable {
    var url: URL?
    var seed: String

    init(url: URL?, seed: String) {
        self.url = url
        self.seed = seed
    }

    init(_ item: VideoItem) {
        self.init(url: item.thumbnailURL, seed: item.coverSeed ?? item.id)
    }
}

/// Loads thumbnails from the URLs the Data API returned (no other media is fetched or cached),
/// keeps them in memory, and derives an average colour for tinting.
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    private let images = NSCache<NSURL, UIImage>()
    private var colors: [URL: Color] = [:]

    func cachedImage(_ url: URL) -> UIImage? {
        images.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = cachedImage(url) { return cached }
        guard let result = try? await URLSession.shared.data(from: url) else { return nil }
        if let http = result.1 as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
        guard let image = UIImage(data: result.0) else { return nil }
        images.setObject(image, forKey: url as NSURL)
        return image
    }

    func averageColor(for url: URL) async -> Color? {
        if let color = colors[url] { return color }
        guard let image = await image(for: url), let color = ArtworkPalette.averageColor(of: image) else { return nil }
        colors[url] = color
        return color
    }
}

/// Downscale-and-average colour extraction (no dependency): draws the image into an 8x8 bitmap,
/// averages the pixels weighted by saturation so a grey frame doesn't wash out the colour.
enum ArtworkPalette {
    static func averageColor(of image: UIImage) -> Color? {
        guard let cgImage = image.cgImage else { return nil }
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255
            let g = Double(pixels[index + 1]) / 255
            let b = Double(pixels[index + 2]) / 255
            let maxC = max(r, g, b), minC = min(r, g, b)
            let saturation = maxC == 0 ? 0 : (maxC - minC) / maxC
            let w = 0.15 + saturation
            red += r * w
            green += g * w
            blue += b * w
            weight += w
        }
        guard weight > 0 else { return nil }
        return Color(.sRGB, red: red / weight, green: green / weight, blue: blue / weight, opacity: 1)
    }
}

/// Square artwork with continuous corners. 16:9 thumbnails are centre-cropped to the square.
struct ArtworkView: View {
    let source: ArtworkSource
    var cornerRadius: CGFloat = DS.Radius.thumb
    var showsHairline = true

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if source.url == nil {
                    ProceduralCover(seed: source.seed)
                } else {
                    ZStack {
                        DS.raised2
                        Image(systemName: "music.note")
                            .font(.title3)
                            .foregroundStyle(DS.text3)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                if showsHairline {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 0.5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
            .task(id: source.url) {
                guard let url = source.url else {
                    image = nil
                    return
                }
                if let cached = ArtworkLoader.shared.cachedImage(url) {
                    image = cached
                    return
                }
                image = await ArtworkLoader.shared.image(for: url)
            }
    }
}

/// 2x2 collage of the first four distinct covers (a single cover below four).
struct CollageArtwork: View {
    let sources: [ArtworkSource]
    let fallbackSeed: String
    var cornerRadius: CGFloat = DS.Radius.thumb

    var body: some View {
        let distinct = Self.distinct(sources)
        Group {
            if distinct.count >= 4 {
                Color.clear.overlay {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ArtworkView(source: distinct[0], cornerRadius: 0, showsHairline: false)
                            ArtworkView(source: distinct[1], cornerRadius: 0, showsHairline: false)
                        }
                        HStack(spacing: 0) {
                            ArtworkView(source: distinct[2], cornerRadius: 0, showsHairline: false)
                            ArtworkView(source: distinct[3], cornerRadius: 0, showsHairline: false)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(DS.hairline, lineWidth: 0.5)
                )
            } else if let first = distinct.first {
                ArtworkView(source: first, cornerRadius: cornerRadius)
            } else {
                ArtworkView(source: ArtworkSource(url: nil, seed: fallbackSeed), cornerRadius: cornerRadius)
            }
        }
        .accessibilityHidden(true)
    }

    private static func distinct(_ sources: [ArtworkSource]) -> [ArtworkSource] {
        var seen = Set<ArtworkSource>()
        var result: [ArtworkSource] = []
        for source in sources where seen.insert(source).inserted {
            result.append(source)
            if result.count == 4 { break }
        }
        return result
    }
}

/// The "Liked Songs" tile: a raised square with a capri heart.
struct LikedArtwork: View {
    var cornerRadius: CGFloat = DS.Radius.thumb

    var body: some View {
        Color.clear
            .overlay {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x232327), Color(hex: 0x19191D)], startPoint: .top, endPoint: .bottom)
                    GeometryReader { proxy in
                        Image(systemName: "heart.fill")
                            .font(.system(size: max(12, proxy.size.width * 0.28)))
                            .foregroundStyle(DS.accent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(DS.hairline, lineWidth: 0.5)
            )
            .accessibilityHidden(true)
    }
}
