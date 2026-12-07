import Foundation
import ZIPFoundation

struct FilamentUse: Hashable, Identifiable {
    var id: Int            // slot / filament number from the slicer
    var type: String       // "PLA", "PETG", …
    var colorHex: String   // "#RRGGBB"
    var grams: Double
}

struct PlateEstimate: Hashable, Identifiable {
    var id: Int
    var seconds: Int?
    var filaments: [FilamentUse]
    var totalGrams: Double { filaments.reduce(0) { $0 + $1.grams } }
}

/// What a sliced file says a print will use.
struct PrintEstimate: Hashable, Identifiable {
    var id = UUID()
    var name: String
    var plates: [PlateEstimate]
    /// True when the file has filament types but no gram figures (an unsliced project).
    var needsSlicing = false
}

enum PrintFileError: LocalizedError {
    case unreadable, nothingFound
    var errorDescription: String? {
        switch self {
        case .unreadable: return "Spoolrack couldn't open that file."
        case .nothingFound: return "No filament usage found. Slice the model in Bambu Studio, Orca or PrusaSlicer and use the sliced file (.gcode.3mf or .gcode)."
        }
    }
}

/// Reads filament usage from sliced print files:
/// - Bambu Studio / Orca `.3mf` (`Metadata/slice_info.config`, one `<filament used_g=…>` per filament per plate)
/// - `.gcode` headers written by Bambu Studio, OrcaSlicer and PrusaSlicer (`; filament used [g] = 12.3, 4.5`)
enum PrintFileParser {
    static func parse(fileURL: URL) throws -> PrintEstimate {
        let name = fileURL.deletingPathExtension().lastPathComponent.replacingOccurrences(of: ".gcode", with: "")
        let ext = fileURL.pathExtension.lowercased()
        if ext == "3mf" { return try parse3MF(fileURL, name: name) }
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { throw PrintFileError.unreadable }
        return try parseGcode(text, name: name)
    }

    // MARK: 3MF
    static func parse3MF(_ url: URL, name: String) throws -> PrintEstimate {
        guard let archive = try? Archive(url: url, accessMode: .read) else { throw PrintFileError.unreadable }
        func read(_ path: String) -> Data? {
            guard let entry = archive[path] else { return nil }
            var out = Data()
            _ = try? archive.extract(entry) { out.append($0) }
            return out.isEmpty ? nil : out
        }
        if let xml = read("Metadata/slice_info.config") {
            let plates = parseSliceInfo(xml).filter { !$0.filaments.isEmpty }
            if !plates.isEmpty { return PrintEstimate(name: name, plates: plates) }
        }
        // Unsliced project: no grams, but we can still list what it wants.
        if let cfg = read("Metadata/project_settings.config"), let uses = projectFilaments(cfg), !uses.isEmpty {
            return PrintEstimate(name: name, plates: [PlateEstimate(id: 1, seconds: nil, filaments: uses)], needsSlicing: true)
        }
        throw PrintFileError.nothingFound
    }

    /// `slice_info.config`: `<plate><metadata key="index" value="1"/><metadata key="prediction" value="3600"/><filament id="1" type="PLA" color="#FFFFFF" used_g="9.8"/></plate>`
    static func parseSliceInfo(_ xml: Data) -> [PlateEstimate] {
        let d = SliceInfoDelegate()
        let p = XMLParser(data: xml); p.delegate = d; p.parse()
        return d.plates
    }

    private final class SliceInfoDelegate: NSObject, XMLParserDelegate {
        var plates: [PlateEstimate] = []
        private var current: PlateEstimate?
        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
            switch name {
            case "plate": current = PlateEstimate(id: plates.count + 1, seconds: nil, filaments: [])
            case "metadata":
                guard current != nil, let k = a["key"], let v = a["value"] else { return }
                if k == "index", let i = Int(v) { current?.id = i }
                if k == "prediction", let s = Double(v) { current?.seconds = Int(s) }
            case "filament":
                guard current != nil, let g = Double(a["used_g"] ?? "") else { return }
                let id = Int(a["id"] ?? "") ?? ((current?.filaments.count ?? 0) + 1)
                current?.filaments.append(FilamentUse(id: id, type: a["type"] ?? "PLA", colorHex: normalizeHex(a["color"]), grams: g))
            default: break
            }
        }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "plate", let c = current { plates.append(c); current = nil }
        }
    }

    /// `project_settings.config` is JSON with `filament_type` and `filament_colour` arrays.
    static func projectFilaments(_ data: Data) -> [FilamentUse]? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let types = o["filament_type"] as? [String] else { return nil }
        let colors = o["filament_colour"] as? [String] ?? []
        return types.enumerated().map { FilamentUse(id: $0.offset + 1, type: $0.element, colorHex: normalizeHex(colors.indices.contains($0.offset) ? colors[$0.offset] : nil), grams: 0) }
    }

    // MARK: G-code
    static func parseGcode(_ text: String, name: String) throws -> PrintEstimate {
        // Headers sit at the top, but PrusaSlicer/Orca also write them at the end of big files.
        let head = String(text.prefix(300_000)), tail = String(text.suffix(300_000))
        let blob = head + "\n" + tail
        func line(_ keys: [String]) -> String? {
            for k in keys {
                if let r = blob.range(of: "(?m)^;\\s*" + NSRegularExpression.escapedPattern(for: k) + "\\s*[=:]\\s*(.+)$", options: .regularExpression) {
                    let l = String(blob[r])
                    if let eq = l.firstIndex(where: { $0 == "=" || $0 == ":" }) { return String(l[l.index(after: eq)...]).trimmingCharacters(in: .whitespaces) }
                }
            }
            return nil
        }
        func list(_ s: String?, sep: Character) -> [String] { (s ?? "").split(separator: sep).map { $0.trimmingCharacters(in: .whitespaces) } }

        let grams = list(line(["filament used [g]"]), sep: ",").compactMap(Double.init)
        let types = list(line(["filament_type"]), sep: ";")
        let colors = list(line(["filament_colour", "extruder_colour"]), sep: ";")
        var uses: [FilamentUse] = []
        for (i, g) in grams.enumerated() where g > 0 {
            uses.append(FilamentUse(id: i + 1, type: types.indices.contains(i) ? types[i] : "PLA",
                                    colorHex: normalizeHex(colors.indices.contains(i) ? colors[i] : nil), grams: g))
        }
        if uses.isEmpty, let total = Double(line(["total filament weight [g]"]) ?? ""), total > 0 {
            uses = [FilamentUse(id: 1, type: types.first ?? "PLA", colorHex: normalizeHex(colors.first), grams: total)]
        }
        guard !uses.isEmpty else { throw PrintFileError.nothingFound }
        var seconds: Int?
        if let t = line(["total estimated time", "estimated printing time (normal mode)"]) { seconds = parseDuration(t) }
        return PrintEstimate(name: name, plates: [PlateEstimate(id: 1, seconds: seconds, filaments: uses)])
    }

    /// "1d 2h 3m 4s", "2h 15m", "45m 10s"
    static func parseDuration(_ s: String) -> Int? {
        var total = 0, found = false
        for (suffix, mult) in [("d", 86400), ("h", 3600), ("m", 60), ("s", 1)] {
            if let r = s.range(of: "(\\d+)\\s*" + suffix + "(?![a-z])", options: .regularExpression),
               let n = Int(s[r].filter(\.isNumber)) { total += n * mult; found = true }
        }
        return found ? total : nil
    }

    static func normalizeHex(_ s: String?) -> String {
        guard var h = s?.trimmingCharacters(in: .whitespaces), !h.isEmpty else { return "#888888" }
        if h.hasPrefix("#") { h.removeFirst() }
        if h.count == 8 { h = String(h.prefix(6)) }          // drop alpha from #RRGGBBAA
        return h.count == 6 && h.allSatisfy(\.isHexDigit) ? "#" + h.uppercased() : "#888888"
    }
}

/// Suggests which of your spools a sliced filament should be taken from.
enum SpoolMatcher {
    static func colorDistance(_ a: String, _ b: String) -> Double {
        guard let x = ColorFamily.rgb(a), let y = ColorFamily.rgb(b) else { return 255 }
        let dr = x.0 - y.0, dg = x.1 - y.1, db = x.2 - y.2
        return (dr * dr + dg * dg + db * db).squareRoot() * 0.6   // 0 (identical) … ~440 (black vs white)
    }

    /// PLA, PLA+, PLA Silk… are all "PLA" for matching; "PETG" must match "PETG".
    static func sameFamily(_ slicerType: String, _ material: String) -> Bool {
        func base(_ s: String) -> String {
            let u = s.uppercased()
            if u.hasPrefix("PLA") { return "PLA" }
            if u.hasPrefix("PETG") || u == "PET" { return "PETG" }
            if u.hasPrefix("ABS") { return "ABS" }
            if u.hasPrefix("ASA") { return "ASA" }
            if u.hasPrefix("TPU") || u.hasPrefix("TPE") { return "TPU" }
            return u
        }
        return base(slicerType) == base(material)
    }

    /// Best spool for a filament, or nil if the rack is empty. Lower score = better.
    static func best(for use: FilamentUse, copies: Int, in spools: [Spool], loaded: Set<UUID>) -> Spool? {
        func score(_ s: Spool) -> Double {
            var v = colorDistance(use.colorHex, s.hex)
            if !sameFamily(use.type, s.material) { v += 150 }
            if s.remainingG < use.grams * Double(copies) { v += 200 }
            if loaded.contains(s.id) { v -= 30 }
            return v
        }
        return spools.filter { $0.retiredAt == nil }.min { score($0) < score($1) }
    }
}
