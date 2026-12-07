import SwiftUI
import PhotosUI
import Vision
import UIKit

/// What a slicer screenshot says: how long the print takes and how much filament it uses.
struct ScreenshotReading: Equatable {
    var seconds: Int?
    var grams: [Double] = []          // per-filament figures, in the order they appear
    var totalGrams: Double?           // a line that says "total"
    /// The per-filament figures, or the total if that's all there is.
    var filamentGrams: [Double] { grams.isEmpty ? (totalGrams.map { [$0] } ?? []) : grams }
    var isEmpty: Bool { seconds == nil && filamentGrams.isEmpty }
}

enum ScreenshotReader {
    /// Reads text from an image on the device (nothing leaves the phone), then looks for a time and grams.
    static func read(_ image: UIImage) async throws -> ScreenshotReading {
        let lines = try await Task.detached { try recognize(image) }.value
        return parse(lines)
    }

    private static func recognize(_ image: UIImage) throws -> [String] {
        guard let cg = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: cg, orientation: cgOrientation(image.imageOrientation)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    private static func cgOrientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    static func parse(_ lines: [String]) -> ScreenshotReading {
        var r = ScreenshotReading()
        for raw in lines {
            let line = raw.lowercased()
            if r.seconds == nil, let s = seconds(in: line) { r.seconds = s }
            for g in gramValues(in: line) {
                if line.contains("total") { r.totalGrams = g } else { r.grams.append(g) }
            }
        }
        return r
    }

    /// "estimated time: 1h 23m", "Total time 02:14:33", or a line that is just "15 min".
    static func seconds(in line: String) -> Int? {
        var l = line.lowercased()
        let named = l.contains("time") || l.contains("duration") || l.contains("eta")
        let bare = l.range(of: #"^[\d\s:.dhmins]+$"#, options: .regularExpression) != nil
        guard named || bare else { return nil }
        if let m = l.range(of: #"\b\d{1,3}:\d{2}(?::\d{2})?\b"#, options: .regularExpression) {
            let parts = l[m].split(separator: ":").compactMap { Int($0) }
            if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
            if parts.count == 2 { return parts[0] * 3600 + parts[1] * 60 }
        }
        for (word, unit) in [("hours", "h"), ("hour", "h"), ("hrs", "h"), ("hr", "h"), ("minutes", "m"), ("minute", "m"),
                             ("mins", "m"), ("min", "m"), ("seconds", "s"), ("secs", "s"), ("sec", "s")] {
            l = l.replacingOccurrences(of: word, with: unit)
        }
        guard let s = PrintFileParser.parseDuration(l), s > 0 else { return nil }
        return s
    }

    /// "12.34 g", "5,6g" (but not "1.2 kg" or "0.2mm").
    static func gramValues(in line: String) -> [Double] {
        var out: [Double] = []
        var rest = line.lowercased()[...]
        while let r = rest.range(of: #"(\d+(?:[.,]\d+)?)\s*g(?![a-z])"#, options: .regularExpression) {
            let digits = rest[r].dropLast().filter { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".")
            if let g = Double(digits), g > 0, g < 20_000 { out.append(g) }
            rest = rest[r.upperBound...]
        }
        return out
    }
}

/// A button that lets you pick a slicer screenshot (or any photo) and reports what it reads.
struct ScreenshotImportButton: View {
    var onRead: (ScreenshotReading) -> Void
    @State private var item: PhotosPickerItem?
    @State private var status: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PhotosPicker(selection: $item, matching: .images) {
                Label("Read from a screenshot or photo", systemImage: "text.viewfinder")
            }
            if let status { Text(status).font(.caption).foregroundStyle(.secondary) }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            status = "Reading…"
            Task { await load(new) }
        }
    }

    private func load(_ picked: PhotosPickerItem) async {
        defer { item = nil }
        guard let data = try? await picked.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
            status = "Couldn't open that image."; return
        }
        guard let r = try? await ScreenshotReader.read(img) else { status = "Couldn't read any text from that image."; return }
        if r.isEmpty { status = "Didn't find a print time or filament weight in that image."; return }
        var found: [String] = []
        if let s = r.seconds { found.append(PrintTime.words(s)) }
        let g = r.filamentGrams
        if !g.isEmpty { found.append(g.count == 1 ? Grams.format(g[0]) : "\(g.count) filament weights") }
        status = "Found " + found.joined(separator: " and ") + ". Check them before saving."
        onRead(r)
    }
}
