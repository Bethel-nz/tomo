import CoreImage.CIFilterBuiltins
import SwiftUI

/// A paper card for sharing a lesson snippet as an image. The QR code carries the snippet text.
struct ShareCard: View {
    let text: String
    var date = Date()

    private var body_: String {
        text.count > 600 ? String(text.prefix(600)) + "…" : text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("tomo · japanese")
                Spacer()
                Text(date.formatted(.iso8601.year().month().day()))
            }
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(.black.opacity(0.45))

            Text(body_.markdown)
                .font(.system(size: 15))
                .lineSpacing(3)
                .foregroundStyle(.black.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .bottom) {
                HStack(spacing: 6) {
                    TomoMark(size: 20)
                    Text("Tomo").font(.system(size: 13, weight: .semibold))
                }
                Spacer()
                QRCode(text: String(body_.markdown.characters))
                    .frame(width: 58, height: 58)
            }
            .foregroundStyle(.black)
        }
        .padding(22)
        .frame(width: 340)
        .background(Theme.paper, in: .rect(cornerRadius: 22))
    }
}

struct QRCode: View {
    let text: String

    var body: some View {
        if let image = Self.make(text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("QR code with the snippet text")
        }
    }

    static func make(_ text: String) -> UIImage? {
        // QR capacity is about 2 KB at medium error correction; trim to be safe.
        var payload = text
        while payload.utf8.count > 1200 { payload.removeLast() }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct ShareCardSheet: View {
    let text: String
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Close")
            }

            Spacer(minLength: 0)
            ShareCard(text: text)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
            Spacer(minLength: 0)

            if let image {
                ShareLink(item: Image(uiImage: image),
                          preview: SharePreview("Tomo card", image: Image(uiImage: image))) {
                    Label("Share image", systemImage: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.userBubble)
                .controlSize(.large)
            }
        }
        .padding(20)
        .presentationBackground(.ultraThinMaterial)
        .onAppear {
            let renderer = ImageRenderer(content: ShareCard(text: text).padding(24))
            renderer.scale = 3
            image = renderer.uiImage
        }
    }
}
