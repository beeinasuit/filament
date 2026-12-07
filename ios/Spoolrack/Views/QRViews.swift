import SwiftUI
import VisionKit
import CoreImage.CIFilterBuiltins

enum QRCode {
    /// Black-on-white QR image for a string, sharp at any size.
    static func image(_ text: String, size: CGFloat = 200) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let scale = max(1, (size * UIScreen.main.scale / out.extent.width).rounded(.down))
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// One printable spool label: QR code plus the details you want to read from across the room.
struct SpoolLabel: View {
    let spool: Spool
    var body: some View {
        HStack(spacing: 10) {
            if let img = QRCode.image(SpoolTag.url(for: spool.id).absoluteString, size: 80) {
                Image(uiImage: img).interpolation(.none).resizable().frame(width: 80, height: 80)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle().fill(filamentStyle(spool)).frame(width: 14, height: 14).overlay(Circle().stroke(.black.opacity(0.4), lineWidth: 0.5))
                    Text(spool.color.isEmpty ? spool.title : spool.color).font(.system(size: 15, weight: .bold)).lineLimit(1)
                }
                Text(spool.title).font(.system(size: 11)).lineLimit(1)
                Text("\(spool.material) · \(Int(spool.sizeG)) g").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.black)
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: 260, height: 96)
        .background(.white)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.25), lineWidth: 0.5))
    }
}

/// Pick spools, get a PDF of labels (2 × 7 per US Letter page) to print or share.
struct LabelSheetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID>
    @State private var pdfURL: URL?

    init(preselected: UUID? = nil) {
        _selected = State(initialValue: preselected.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(RackSort.rainbow.sorted(store.shelf)) { s in
                        Button {
                            if selected.contains(s.id) { selected.remove(s.id) } else { selected.insert(s.id) }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(s.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.accentColor)
                                Circle().fill(filamentStyle(s)).frame(width: 20, height: 20)
                                Text("\(s.color.isEmpty ? s.title : s.color) · \(s.title)").foregroundStyle(.primary)
                            }
                        }
                    }
                } header: {
                    HStack { Text("\(selected.count) selected"); Spacer()
                        Button(selected.count == store.shelf.count ? "None" : "All") {
                            selected = selected.count == store.shelf.count ? [] : Set(store.shelf.map(\.id))
                        }.font(.footnote) }
                } footer: { Text("Scan a label with Spoolrack's QR scanner, or with the iPhone camera, to open the spool. Labels print 14 to a US Letter page.") }
            }
            .navigationTitle("QR labels").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if let pdfURL { ShareLink(item: pdfURL) { Label("Share / Print", systemImage: "square.and.arrow.up") } }
                }
            }
            .task(id: selected) { pdfURL = selected.isEmpty ? nil : makePDF() }
        }
    }

    @MainActor private func makePDF() -> URL? {
        let spools = store.shelf.filter { selected.contains($0.id) }
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let cols = 2, rows = 7, cw: CGFloat = 270, ch: CGFloat = 100
        let x0 = (page.width - cw * CGFloat(cols)) / 2, y0: CGFloat = 46
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Spoolrack-labels.pdf")
        let r = UIGraphicsPDFRenderer(bounds: page)
        let data = r.pdfData { ctx in
            for (i, s) in spools.enumerated() {
                if i % (cols * rows) == 0 { ctx.beginPage() }
                let k = i % (cols * rows)
                let rect = CGRect(x: x0 + CGFloat(k % cols) * cw + 5, y: y0 + CGFloat(k / cols) * ch + 2, width: 260, height: 96)
                let renderer = ImageRenderer(content: SpoolLabel(spool: s))
                renderer.scale = 3
                renderer.uiImage?.draw(in: rect)
            }
        }
        try? data.write(to: url)
        return url
    }
}

/// Live QR scanner using VisionKit. Calls `onCode` with the first QR payload it sees.
struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                           qualityLevel: .balanced, recognizesMultipleItems: false,
                                           isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning { try? vc.startScanning() }
    }
    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) { vc.stopScanning() }
    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for case .barcode(let b) in items { if let v = b.payloadStringValue { done = true; onCode(v); return } }
        }
    }
}

struct QRScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onCode: (String) -> Void
    var body: some View {
        NavigationStack {
            Group {
                if QRScannerView.isAvailable {
                    QRScannerView { code in dismiss(); onCode(code) }.ignoresSafeArea()
                } else {
                    ContentUnavailableView("Camera scanning isn't available", systemImage: "qrcode.viewfinder",
                        description: Text("Allow camera access for Spoolrack in Settings, or scan the label with the iPhone camera app."))
                }
            }
            .navigationTitle("Scan QR label").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
