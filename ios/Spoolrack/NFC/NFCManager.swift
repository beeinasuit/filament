import Foundation
import CoreNFC

/// What we found on a tag.
enum TagContent {
    case spool(UUID)               // a tag written by this app
    case openSpool(OpenSpoolInfo)  // an OpenSpool-format tag (e.g. made by another app)
    case empty
    case unknown
}

struct OpenSpoolInfo {
    var brand = "", type = "PLA", colorHex = "#888888"
    var minTemp: Int?, maxTemp: Int?
}

enum NFCFailure: Error, LocalizedError {
    case unavailable, cancelled, notWritable, tooSmall, message(String)
    var errorDescription: String? {
        switch self {
        case .unavailable: return "NFC isn't available on this device."
        case .cancelled: return nil
        case .notWritable: return "This tag is read-only or locked."
        case .tooSmall: return "This tag is too small. Use an NTAG215 or NTAG216."
        case .message(let m): return m
        }
    }
}

/// Reads and writes NDEF tags.
///
/// Each tag we write holds two records:
///  1. a URI record `spoolrack://spool/<uuid>` so the app (and the iPhone's background tag reading) can open the spool;
///  2. an OpenSpool JSON record (`application/json`) so compatible printers / apps can read brand, type and color.
/// Bambu Lab's factory RFID tags are Mifare Classic, which iOS can't read or write.
final class NFCManager: NSObject, NFCNDEFReaderSessionDelegate {
    enum Mode { case read, write(NFCNDEFMessage) }

    static var isAvailable: Bool { NFCNDEFReaderSession.readingAvailable }

    private var session: NFCNDEFReaderSession?
    private var mode: Mode = .read
    private var completion: ((Result<NFCNDEFMessage?, NFCFailure>) -> Void)?
    private var finished = false

    func begin(_ mode: Mode, prompt: String, completion: @escaping (Result<NFCNDEFMessage?, NFCFailure>) -> Void) {
        guard Self.isAvailable else { completion(.failure(.unavailable)); return }
        self.mode = mode; self.completion = completion; self.finished = false
        let s = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        s.alertMessage = prompt
        session = s
        s.begin()
    }

    private func finish(_ result: Result<NFCNDEFMessage?, NFCFailure>, message: String? = nil, session: NFCNDEFReaderSession) {
        guard !finished else { return }
        finished = true
        if case .failure(let f) = result, let d = f.errorDescription { session.invalidate(errorMessage: d) }
        else {
            if let message { session.alertMessage = message }
            session.invalidate()
        }
        let cb = completion; completion = nil
        DispatchQueue.main.async { cb?(result) }
    }

    // MARK: NFCNDEFReaderSessionDelegate
    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        guard !finished else { return }
        finished = true
        let code = (error as? NFCReaderError)?.code
        let cb = completion; completion = nil
        let failure: NFCFailure = (code == .readerSessionInvalidationErrorUserCanceled || code == .readerSessionInvalidationErrorFirstNDEFTagRead)
            ? .cancelled : .message(error.localizedDescription)
        DispatchQueue.main.async { cb?(.failure(failure)) }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        if tags.count > 1 {
            session.alertMessage = "More than one tag found. Hold just one near the phone."
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { session.restartPolling() }
            return
        }
        session.connect(to: tag) { [weak self] error in
            guard let self else { return }
            if let error { return self.finish(.failure(.message(error.localizedDescription)), session: session) }
            tag.queryNDEFStatus { status, capacity, error in
                if let error { return self.finish(.failure(.message(error.localizedDescription)), session: session) }
                switch self.mode {
                case .read:
                    tag.readNDEF { message, error in
                        if let error {
                            if (error as? NFCReaderError)?.code == .ndefReaderSessionErrorZeroLengthMessage {
                                return self.finish(.success(nil), message: "Empty tag", session: session)
                            }
                            return self.finish(.failure(.message(error.localizedDescription)), session: session)
                        }
                        self.finish(.success(message), message: "Tag read", session: session)
                    }
                case .write(let message):
                    guard status == .readWrite else { return self.finish(.failure(.notWritable), session: session) }
                    guard message.length <= capacity else { return self.finish(.failure(.tooSmall), session: session) }
                    tag.writeNDEF(message) { error in
                        if let error { return self.finish(.failure(.message(error.localizedDescription)), session: session) }
                        self.finish(.success(message), message: "Tag written", session: session)
                    }
                }
            }
        }
    }
}

// MARK: - Tag payloads
enum SpoolTag {
    static let scheme = "spoolrack"

    static func url(for id: UUID) -> URL { URL(string: "\(scheme)://spool/\(id.uuidString)")! }

    static func spoolID(from url: URL) -> UUID? {
        guard url.scheme == scheme, url.host == "spool" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    static func message(for spool: Spool) -> NFCNDEFMessage? {
        guard let uriRecord = NFCNDEFPayload.wellKnownTypeURIPayload(url: url(for: spool.id)) else { return nil }
        var records = [uriRecord]
        if let json = openSpoolJSON(for: spool) {
            records.append(NFCNDEFPayload(format: .media, type: Data("application/json".utf8), identifier: Data(), payload: json))
        }
        return NFCNDEFMessage(records: records)
    }

    private static let defaultTemps: [String: (Int, Int)] = [
        "PLA": (190, 230), "PLA+": (200, 235), "PLA Pro": (200, 235), "PLA Silk": (200, 230), "PLA Matte": (190, 230),
        "PETG": (220, 250), "ABS": (240, 270), "ASA": (240, 270), "TPU": (210, 240), "PC": (260, 290), "Nylon": (240, 270),
    ]

    static func openSpoolJSON(for s: Spool) -> Data? {
        var dict: [String: Any] = [
            "protocol": "openspool", "version": "1.0",
            "type": s.material.isEmpty ? "PLA" : s.material,
            "color_hex": s.hex.replacingOccurrences(of: "#", with: "").uppercased(),
            "brand": s.brand.isEmpty ? "Generic" : s.brand,
        ]
        if let n = Int(s.nozzleTemp) { dict["min_temp"] = n - 10; dict["max_temp"] = n + 10 }
        else if let t = defaultTemps[s.material] { dict["min_temp"] = t.0; dict["max_temp"] = t.1 }
        return try? JSONSerialization.data(withJSONObject: dict)
    }

    static func parse(_ message: NFCNDEFMessage?) -> TagContent {
        guard let message, !message.records.isEmpty else { return .empty }
        for r in message.records {
            if let url = r.wellKnownTypeURIPayload(), let id = spoolID(from: url) { return .spool(id) }
        }
        for r in message.records {
            guard let obj = try? JSONSerialization.jsonObject(with: r.payload) as? [String: Any],
                  (obj["protocol"] as? String) == "openspool" else { continue }
            var info = OpenSpoolInfo()
            info.brand = obj["brand"] as? String ?? ""
            info.type = obj["type"] as? String ?? "PLA"
            if let hex = obj["color_hex"] as? String { info.colorHex = "#" + hex.replacingOccurrences(of: "#", with: "") }
            info.minTemp = (obj["min_temp"] as? NSNumber)?.intValue
            info.maxTemp = (obj["max_temp"] as? NSNumber)?.intValue
            return .openSpool(info)
        }
        return .unknown
    }
}
