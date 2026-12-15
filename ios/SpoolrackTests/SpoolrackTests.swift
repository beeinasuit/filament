import XCTest
@testable import Spoolrack

final class SpoolrackTests: XCTestCase {
    func testWeighMath() {
        XCTAssertEqual(Grams.remaining(scale: 780, tare: 230), 550)
        XCTAssertEqual(Grams.remaining(scale: 100, tare: 230), 0)
        XCTAssertEqual(Grams.remaining(scale: 1300, tare: 230, size: 1000), 1000)
    }

    func testWindRadiusBounds() {
        XCTAssertEqual(windRadius(fraction: 1), 1, accuracy: 0.0001)
        XCTAssertEqual(windRadius(fraction: 0), 0.36, accuracy: 0.0001)
        XCTAssertLessThan(windRadius(fraction: 0.25), windRadius(fraction: 0.5))
    }

    func testColorFamilies() {
        var s = Spool(); s.hex = "#d93a3a"; XCTAssertEqual(ColorFamily.of(s), .red)
        s.hex = "#2f6fe0"; XCTAssertEqual(ColorFamily.of(s), .blue)
        s.hex = "#888888"; s.color = "Silk Gold"; XCTAssertEqual(ColorFamily.of(s), .yellow)
        s.color = "Celestial Rainbow"; XCTAssertEqual(ColorFamily.of(s), .multi)
        s.colorFamily = "Pink"; XCTAssertEqual(ColorFamily.of(s), .pink)
    }

    func testRainbowSortPutsRedBeforeBlueBeforeBlack() {
        func mk(_ hex: String) -> Spool { var s = Spool(); s.hex = hex; return s }
        let sorted = RackSort.rainbow.sorted([mk("#1b1b1d"), mk("#2f6fe0"), mk("#d93a3a")])
        XCTAssertEqual(sorted.map(\.hex), ["#d93a3a", "#2f6fe0", "#1b1b1d"])
    }

    func testPrintTimerStopsAtEstimate() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var p = ActivePrint(); p.startedAt = start; p.estimatedSeconds = 3600
        XCTAssertEqual(p.elapsed(at: start.addingTimeInterval(600)), 600)
        XCTAssertFalse(p.isDone(at: start.addingTimeInterval(3599)))
        XCTAssertTrue(p.isDone(at: start.addingTimeInterval(3600)))
        XCTAssertEqual(p.elapsed(at: start.addingTimeInterval(9000)), 3600)
        p.estimatedSeconds = nil   // no estimate: keeps counting, never done
        XCTAssertEqual(p.elapsed(at: start.addingTimeInterval(9000)), 9000)
        XCTAssertFalse(p.isDone(at: start.addingTimeInterval(9000)))
    }

    @MainActor func testLogUsageAndUndo() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("t-\(UUID()).json"))
        var s = Spool(); s.price = 20; store.add([s])
        let entry = store.logUsage(name: "Benchy", items: [(s.id, 100), (s.id, 50)])
        XCTAssertEqual(store.spool(s.id)?.remainingG, 850)
        XCTAssertEqual(entry?.cost ?? 0, 3.0, accuracy: 0.001)
        store.undo(entry!)
        XCTAssertEqual(store.spool(s.id)?.remainingG, 1000)
    }

    func testWebBackupImport() throws {
        let json = """
        {"app":"filament-inventory","version":2,"threshold":200,"ams":{"units":2},
         "spools":[{"id":"7b1c1f5e-0000-4000-8000-000000000001","brand":"Polymaker","line":"PolyLite","material":"PLA",
         "color":"Green","hex":"#2f9e55","sizeG":1000,"remainingG":640,"price":"9.89","purchaseDate":"2025-03-01","createdAt":1700000000000,"amsSlot":"A1"}],
         "prints":[],"wishlist":[{"id":"w1","color":"Silk Gold","hex":"#d4af37","material":"PLA"}]}
        """
        let snap = try BackupImport.snapshot(from: Data(json.utf8))
        XCTAssertEqual(snap.settings.lowThresholdG, 200)
        XCTAssertEqual(snap.settings.amsUnits, 2)
        XCTAssertEqual(snap.spools.first?.remainingG, 640)
        XCTAssertEqual(snap.spools.first?.price, 9.89)
        XCTAssertEqual(snap.spools.first?.amsSlot, "A1")
        XCTAssertNotNil(snap.spools.first?.purchaseDate)
        XCTAssertEqual(snap.wishlist.first?.color, "Silk Gold")
    }

    func testSnapshotRoundTrip() throws {
        var snap = Snapshot(); snap.spools = [Spool()]
        let data = try Store.encoder.encode(snap)
        XCTAssertEqual(try BackupImport.snapshot(from: data).spools.count, 1)
    }

    func testTagURL() {
        let id = UUID()
        XCTAssertEqual(SpoolTag.spoolID(from: SpoolTag.url(for: id)), id)
        XCTAssertNil(SpoolTag.spoolID(from: URL(string: "https://example.com/spool/\(id)")!))
    }

    func testOpenSpoolJSON() throws {
        var s = Spool(); s.brand = "Polymaker"; s.material = "PETG"; s.hex = "#2f6fe0"; s.nozzleTemp = "240"
        let obj = try JSONSerialization.jsonObject(with: SpoolTag.openSpoolJSON(for: s)!) as! [String: Any]
        XCTAssertEqual(obj["protocol"] as? String, "openspool")
        XCTAssertEqual(obj["color_hex"] as? String, "2F6FE0")
        XCTAssertEqual(obj["min_temp"] as? Int, 230)
    }
}

final class SpoolStyleTests: XCTestCase {
    func testOldSettingsWithoutStyleStillDecode() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"lowThresholdG":200,"amsUnits":2,"showGrams":true}"#.utf8))
        XCTAssertEqual(s.spoolStyle, .white)
        XCTAssertEqual(s.lowThresholdG, 200)
    }
    func testAlternateIconNames() {
        XCTAssertNil(SpoolStyle.white.alternateIconName)
        XCTAssertEqual(SpoolStyle.black.alternateIconName, "AppIconBlack")
        XCTAssertEqual(SpoolStyle.cardboard.alternateIconName, "AppIconCardboard")
    }
}

final class RackGroupingTests: XCTestCase {
    private func mk(_ brand: String, _ material: String, _ hex: String) -> Spool {
        var s = Spool(); s.brand = brand; s.material = material; s.hex = hex; return s
    }
    func testGroupByBrandPutsNoBrandLast() {
        let list = [mk("", "PLA", "#d93a3a"), mk("Polymaker", "PLA", "#2f6fe0"), mk("Anycubic", "PETG", "#1b1b1d")]
        XCTAssertEqual(RackGrouping.sections(list, by: .brand, sort: .rainbow).map(\.title), ["Anycubic", "Polymaker", "No brand"])
    }
    func testGroupByTypeFollowsMaterialOrder() {
        let list = [mk("A", "TPU", "#888888"), mk("A", "PETG", "#888888"), mk("A", "PLA", "#888888")]
        XCTAssertEqual(RackGrouping.sections(list, by: .type, sort: .rainbow).map(\.title), ["PLA", "PETG", "TPU"])
    }
    func testGroupByColorFollowsRainbow() {
        let list = [mk("A", "PLA", "#1b1b1d"), mk("A", "PLA", "#2f6fe0"), mk("A", "PLA", "#d93a3a")]
        XCTAssertEqual(RackGrouping.sections(list, by: .color, sort: .rainbow).map(\.title), ["Red", "Blue", "Black"])
    }
    func testSingleKeepsEverythingInOneRack() {
        let s = RackGrouping.sections([mk("A", "PLA", "#888888"), mk("B", "ABS", "#888888")], by: .single, sort: .rainbow)
        XCTAssertEqual(s.count, 1); XCTAssertEqual(s[0].spools.count, 2)
    }
}

final class SavedViewTests: XCTestCase {
    func testMatchesAndSuggestedName() {
        let v = SavedView(name: "Blue PETG", material: "PETG", brand: nil, colorFamily: .blue, lowOnly: false, group: .brand, sort: .rainbow)
        XCTAssertTrue(v.matches(material: "PETG", brand: nil, colorFamily: .blue, lowOnly: false, group: .brand, sort: .rainbow))
        XCTAssertFalse(v.matches(material: "PLA", brand: nil, colorFamily: .blue, lowOnly: false, group: .brand, sort: .rainbow))
        XCTAssertEqual(SavedView.suggestedName(material: "PETG", brand: nil, colorFamily: .blue, lowOnly: false, group: .brand), "PETG · Blue · by brand")
        XCTAssertEqual(SavedView.suggestedName(material: nil, brand: nil, colorFamily: nil, lowOnly: false, group: .single), "My view")
    }

    @MainActor func testSaveReplacesSameNameAndPersists() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("v-\(UUID()).json")
        let store = Store(fileURL: url)
        store.saveView(SavedView(name: "Low PLA", material: "PLA", lowOnly: true))
        store.saveView(SavedView(name: "low pla", material: "PETG"))
        XCTAssertEqual(store.savedViews.count, 1)
        XCTAssertEqual(store.savedViews[0].material, "PETG")
        XCTAssertEqual(Store(fileURL: url).savedViews.count, 1)
    }

    func testOldSnapshotWithoutViewsDecodes() throws {
        let snap = try Store.decoder.decode(Snapshot.self, from: Data(#"{"app":"spoolrack","version":1,"spools":[]}"#.utf8))
        XCTAssertTrue(snap.savedViews.isEmpty)
    }
}

final class GraveyardTests: XCTestCase {
    @MainActor func testRetireAndResurrect() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("g-\(UUID()).json"))
        var s = Spool(); s.amsSlot = "A1"; store.add([s])
        store.retire(s.id)
        XCTAssertTrue(store.shelf.isEmpty)
        XCTAssertEqual(store.graveyard.count, 1)
        XCTAssertNil(store.spool(s.id)?.amsSlot)
        XCTAssertEqual(store.totalRemainingG, 0)
        store.resurrect(s.id)
        XCTAssertEqual(store.shelf.count, 1)
        XCTAssertTrue(store.graveyard.isEmpty)
    }
    func testEpitaphIsStable() {
        let s = Spool()
        XCTAssertEqual(GraveyardView.epitaph(for: s), GraveyardView.epitaph(for: s))
    }
}

final class JobHistoryTests: XCTestCase {
    @MainActor func testJobsListNamedPrintsOnly() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("j-\(UUID()).json"))
        var a = Spool(), b = Spool(); a.price = 20; b.price = 20
        store.add([a, b])
        store.logUsage(name: "Benchy", items: [(a.id, 15), (b.id, 5)])
        store.logUsage(name: "", items: [(a.id, 30)])
        store.logUsage(name: Store.quickUseName, items: [(a.id, 10)])
        store.logUsage(name: "Phone stand", items: [(b.id, 40)])
        let jobsA = store.jobs(for: a.id)
        XCTAssertEqual(jobsA.map(\.name), ["Benchy"])
        XCTAssertEqual(jobsA.first?.grams, 15)
        XCTAssertEqual(Set(store.jobs(for: b.id).map(\.name)), ["Benchy", "Phone stand"])
        XCTAssertEqual(store.printedG(a.id), 55)
    }
}

@MainActor final class RetentionTests: XCTestCase {
    private func makeStore() -> Store {
        Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("r-\(UUID()).json"))
    }
    private func retired(_ store: Store, daysAgo: Int) -> Spool {
        var s = Spool(); s.retiredAt = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()); store.add([s]); return s
    }

    @MainActor func testPruneRemovesOnlyExpired() {
        let store = makeStore()
        let old = retired(store, daysAgo: 200), recent = retired(store, daysAgo: 20)
        store.settings.graveyardRetention = .threeMonths
        XCTAssertEqual(store.graveyardLoss(under: .threeMonths), 1)
        XCTAssertEqual(store.pruneGraveyard(), 1)
        XCTAssertNil(store.spool(old.id)); XCTAssertNotNil(store.spool(recent.id))
    }
    @MainActor func testForeverKeepsEverythingAndNoneDeletesOnRetire() {
        let store = makeStore()
        _ = retired(store, daysAgo: 4000)
        XCTAssertEqual(store.pruneGraveyard(), 0)
        var live = Spool(); store.add([live]); live = store.spool(live.id)!
        store.settings.graveyardRetention = .none
        store.retire(live.id)
        XCTAssertNil(store.spool(live.id))
    }
    @MainActor func testJobsLiveOnTheSpoolAndSurviveUndoOfOthers() {
        let store = makeStore()
        let s = Spool(); store.add([s])
        let e1 = store.logUsage(name: "Benchy", items: [(s.id, 10)])!
        _ = store.logUsage(name: "Vase", items: [(s.id, 20)])
        store.prints.removeAll()                       // print log wiped; job metadata stays on the spool
        XCTAssertEqual(Set(store.jobs(for: s.id).map(\.name)), ["Benchy", "Vase"])
        store.undo(e1)                                  // undo of a print no longer in the log still removes its job
        XCTAssertEqual(store.jobs(for: s.id).map(\.name), ["Vase"])
    }
    func testOldSpoolWithoutJobsDecodes() throws {
        let id = UUID().uuidString
        let json = ##"{"id":"\##(id)","brand":"A","line":"","material":"PLA","color":"","hex":"#888888","colorFamily":"auto","sizeG":1000,"remainingG":500,"spoolType":"plastic","location":"","notes":"","drying":"","nozzleTemp":"","bedTemp":"","tagWritten":false,"createdAt":"2025-01-01T00:00:00Z","updatedAt":"2025-01-01T00:00:00Z"}"##
        let s = try Store.decoder.decode(Spool.self, from: Data(json.utf8))
        XCTAssertNil(s.jobs)
    }
}

final class PrintLogRetentionTests: XCTestCase {
    @MainActor func testPrintLogPrunedButJobNamesStayOnSpool() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("p-\(UUID()).json"))
        let s = Spool(); store.add([s])
        var old = PrintEntry(name: "Old job"); old.at = Calendar.current.date(byAdding: .month, value: -8, to: Date())!
        old.items = [PrintItem(spoolID: s.id, grams: 50, label: "x", hex: "#888888")]
        store.prints = [old]
        store.logUsage(name: "New job", items: [(s.id, 10)])
        XCTAssertEqual(store.printLoss(under: .sixMonths), 1)
        store.settings.graveyardRetention = .sixMonths
        store.pruneHistory()
        XCTAssertEqual(store.prints.map(\.name), ["New job"])
        XCTAssertEqual(store.jobs(for: s.id).map(\.name), ["New job"])
    }
    @MainActor func testDontKeepStillUpdatesSpoolButLeavesNoLog() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("p-\(UUID()).json"))
        let s = Spool(); store.add([s])
        store.settings.graveyardRetention = .none
        store.logUsage(name: "Benchy", items: [(s.id, 15)])
        XCTAssertTrue(store.prints.isEmpty)
        XCTAssertEqual(store.spool(s.id)?.remainingG, 985)
    }
}

final class SyncMergeTests: XCTestCase {
    private func spool(_ g: Double, at: TimeInterval, id: UUID = UUID()) -> Spool {
        var s = Spool(); s.id = id; s.remainingG = g; s.updatedAt = Date(timeIntervalSince1970: at); return s
    }
    func testNewestEditWinsAndBothSidesKeepNewSpools() {
        let id = UUID()
        var a = Snapshot(), b = Snapshot()
        a.spools = [spool(500, at: 100, id: id), spool(1, at: 1)]
        b.spools = [spool(300, at: 200, id: id), spool(2, at: 2)]
        let m = SnapshotMerge.merge(a, b)
        XCTAssertEqual(m.spools.count, 3)
        XCTAssertEqual(m.spools.first { $0.id == id }?.remainingG, 300)
    }
    func testDeletionSurvivesMergeUnlessEditedLater() {
        let id = UUID()
        var a = Snapshot(), b = Snapshot()
        a.tombstones = [Tombstone(id: id, at: Date(timeIntervalSince1970: 150))]
        b.spools = [spool(300, at: 100, id: id)]
        XCTAssertTrue(SnapshotMerge.merge(a, b).spools.isEmpty)
        b.spools = [spool(300, at: 200, id: id)]
        XCTAssertEqual(SnapshotMerge.merge(a, b).spools.count, 1)
    }
    func testSameContentIgnoresOrder() {
        var a = Snapshot(), b = Snapshot()
        let x = spool(1, at: 1), y = spool(2, at: 2)
        a.spools = [x, y]; b.spools = [y, x]
        XCTAssertTrue(SnapshotMerge.sameContent(a, b))
    }
}

final class PrintFileParserTests: XCTestCase {
    func testSliceInfo() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?><config><header><header_item key="X-BBL-Client-Type" value="slicer"/></header>
        <plate><metadata key="index" value="1"/><metadata key="prediction" value="5400"/>
        <filament id="1" tray_info_idx="GFA00" type="PLA" color="#FFFFFF" used_m="3.2" used_g="9.8"/>
        <filament id="3" tray_info_idx="GFG00" type="PETG" color="#2F6FE0" used_m="1.0" used_g="3.1"/></plate>
        <plate><metadata key="index" value="2"/><filament id="1" type="PLA" color="#FFFFFF" used_m="1" used_g="2.5"/></plate></config>
        """
        let plates = PrintFileParser.parseSliceInfo(Data(xml.utf8))
        XCTAssertEqual(plates.count, 2)
        XCTAssertEqual(plates[0].seconds, 5400)
        XCTAssertEqual(plates[0].filaments.map(\.grams), [9.8, 3.1])
        XCTAssertEqual(plates[0].filaments[1].type, "PETG")
        XCTAssertEqual(plates[0].filaments[1].colorHex, "#2F6FE0")
        XCTAssertEqual(plates[1].id, 2)
    }
    func testGcodeHeader() throws {
        let g = "; generated by OrcaSlicer\n; filament used [mm] = 1234.5, 100.0\n; filament used [g] = 12.34, 5.6\n; filament_type = PLA;PETG\n; filament_colour = #FF0000;#00FF00\n; total estimated time: 1h 15m 30s\nG28\n"
        let e = try PrintFileParser.parseGcode(g, name: "Benchy")
        XCTAssertEqual(e.plates[0].filaments.map(\.grams), [12.34, 5.6])
        XCTAssertEqual(e.plates[0].filaments[1].colorHex, "#00FF00")
        XCTAssertEqual(e.plates[0].seconds, 4530)
    }
    func testGcodeWithoutUsageThrows() {
        XCTAssertThrowsError(try PrintFileParser.parseGcode("G28\nG1 X0\n", name: "x"))
    }
    func testMatcherPrefersColorThenAMSAndRejectsWrongMaterial() {
        var red = Spool(); red.hex = "#D93A3A"; red.material = "PLA"
        var blue = Spool(); blue.hex = "#2F6FE0"; blue.material = "PLA"
        var redPETG = Spool(); redPETG.hex = "#D93A3A"; redPETG.material = "PETG"
        let use = FilamentUse(id: 1, type: "PLA", colorHex: "#E03030", grams: 10)
        XCTAssertEqual(SpoolMatcher.best(for: use, copies: 1, in: [blue, redPETG, red], loaded: [])?.id, red.id)
        XCTAssertTrue(SpoolMatcher.sameFamily("PLA", "PLA Silk"))
        XCTAssertFalse(SpoolMatcher.sameFamily("PLA", "PETG"))
    }
}

final class SpoolmanMappingTests: XCTestCase {
    func testSpoolFromRecord() {
        let r: [String: Any] = ["id": 7, "registered": "2025-03-01T10:00:00Z", "last_used": "2025-06-01T10:00:00.123Z",
            "initial_weight": 1000.0, "remaining_weight": 640.5, "price": 12.5, "archived": false, "location": "Shelf 2",
            "filament": ["name": "Bambu Green", "material": "PLA", "color_hex": "3F8E43", "settings_extruder_temp": 220,
                         "vendor": ["name": "Bambu Lab"]]]
        let s = SpoolmanMapping.spool(from: r)
        XCTAssertEqual(s?.spoolmanID, 7); XCTAssertEqual(s?.brand, "Bambu Lab"); XCTAssertEqual(s?.hex, "#3F8E43")
        XCTAssertEqual(s?.remainingG, 640.5); XCTAssertEqual(s?.nozzleTemp, "220"); XCTAssertNil(s?.retiredAt)
    }
    func testArchivedBecomesRetired() {
        let r: [String: Any] = ["id": 1, "archived": true, "filament": ["name": "X"]]
        XCTAssertNotNil(SpoolmanMapping.spool(from: r)?.retiredAt)
    }
    func testBodiesUseNoHashAndKnownFields() {
        var s = Spool(); s.hex = "#2f6fe0"; s.material = "PETG"; s.brand = "Sunlu"; s.color = "Blue"; s.price = 15
        let f = SpoolmanMapping.filamentBody(s, vendorID: 3)
        XCTAssertEqual(f["color_hex"] as? String, "2F6FE0"); XCTAssertEqual(f["vendor_id"] as? Int, 3)
        XCTAssertEqual(f["density"] as? Double, 1.27)
        let b = SpoolmanMapping.spoolBody(s, filamentID: 9)
        XCTAssertEqual(b["filament_id"] as? Int, 9); XCTAssertEqual(b["archived"] as? Bool, false)
    }
    func testClientAddress() throws {
        XCTAssertEqual(try SpoolmanClient(address: "192.168.1.20:7912/").base.absoluteString, "http://192.168.1.20:7912")
        XCTAssertThrowsError(try SpoolmanClient(address: "  "))
    }
}

final class PrintTimerTests: XCTestCase {
    @MainActor func testStartLogAndEnd() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("t-\(UUID()).json"))
        var s = Spool(); s.remainingG = 500; store.add([s])
        store.startPrint(name: "Benchy", estimatedSeconds: 3600, items: [ActiveItem(spoolID: s.id, grams: 10)])
        XCTAssertEqual(store.activePrint?.estimatedSeconds, 3600)
        let e = store.logUsage(name: "Benchy", items: [(s.id, 10)], seconds: 3500)
        XCTAssertEqual(e?.seconds, 3500)
        XCTAssertEqual(store.spool(s.id)?.remainingG, 490)
        store.endPrint()
        XCTAssertNil(store.activePrint)
        UserDefaults.standard.removeObject(forKey: Store.activePrintKey)
    }
    func testOldPrintEntryWithoutSecondsDecodes() throws {
        let json = ##"{"id":"\##(UUID().uuidString)","at":"2025-01-01T00:00:00Z","name":"x","items":[],"cost":0}"##
        let e = try Store.decoder.decode(PrintEntry.self, from: Data(json.utf8))
        XCTAssertNil(e.seconds)
    }
    func testClockFormats() {
        XCTAssertEqual(PrintTime.string(3909), "1:05:09")
        XCTAssertEqual(PrintTime.string(309), "5:09")
        XCTAssertEqual(PrintTime.words(3900), "1 h 5 min")
        XCTAssertEqual(PrintTime.words(720), "12 min")
    }
}

final class ScreenshotReaderTests: XCTestCase {
    func testSlicerSummary() {
        let r = ScreenshotReader.parse(["Layer height 0.2mm", "Estimated time: 1h 23m 4s", "Filament: 12.34 g", "PLA 5,6g", "Total: 17.9 g", "Weight 1.2 kg"])
        XCTAssertEqual(r.seconds, 4984)
        XCTAssertEqual(r.grams, [12.34, 5.6])
        XCTAssertEqual(r.totalGrams, 17.9)
        XCTAssertEqual(r.filamentGrams, [12.34, 5.6])
    }
    func testClockAndWords() {
        XCTAssertEqual(ScreenshotReader.seconds(in: "Print time 02:14:33"), 8073)
        XCTAssertEqual(ScreenshotReader.seconds(in: "Total time 3 hr 5 min"), 11100)
        XCTAssertEqual(ScreenshotReader.seconds(in: "15 min"), 900)
        XCTAssertNil(ScreenshotReader.seconds(in: "Layer height 0.2mm"))
        XCTAssertNil(ScreenshotReader.seconds(in: "Nozzle 220C"))
    }
    func testTotalOnlyFallsBack() {
        let r = ScreenshotReader.parse(["Total filament 45.6 g"])
        XCTAssertEqual(r.filamentGrams, [45.6])
        XCTAssertTrue(ScreenshotReader.parse(["Hello"]).isEmpty)
    }
}

final class AppIconChoiceTests: XCTestCase {
    func testIconNameFollowsChoice() {
        var st = Settings()
        XCTAssertNil(st.iconName)                         // white spool = primary icon
        st.spoolStyle = .black
        XCTAssertEqual(st.iconName, "AppIconBlack")
        st.appIcon = .hamster
        XCTAssertEqual(st.iconName, "AppIconHamster")     // hamster wins over the spool style
    }
    func testOldSettingsDefaultToSpoolIcon() throws {
        let s = try Store.decoder.decode(Settings.self, from: Data(#"{"spoolStyle":"cardboard"}"#.utf8))
        XCTAssertEqual(s.appIcon, .spool)
        XCTAssertEqual(s.iconName, "AppIconCardboard")
    }
}

final class SpoolSearchTests: XCTestCase {
    func testEveryWordMustMatch() {
        var s = Spool(); s.brand = "Bambu Lab"; s.material = "PLA"; s.color = "Jade White"; s.notes = "dry box 2"
        XCTAssertTrue(s.matches(search: ""))
        XCTAssertTrue(s.matches(search: "bambu white"))
        XCTAssertTrue(s.matches(search: "  PLA  jade "))
        XCTAssertTrue(s.matches(search: "dry"))
        XCTAssertFalse(s.matches(search: "bambu petg"))
    }
}

final class PrintSpoolsTests: XCTestCase {
    @MainActor func testOnlyAMSSpoolsOfferedWhenLoaded() {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("p-\(UUID()).json"))
        var a = Spool(), b = Spool(), c = Spool(); a.color = "A"; b.color = "B"; c.color = "C"
        store.add([a, b, c])
        XCTAssertEqual(store.printSpools.count, 3)              // nothing loaded: everything
        store.load(a.id, into: "A1"); store.load(b.id, into: "A2")
        XCTAssertEqual(Set(store.printSpools.map(\.id)), [a.id, b.id])
        store.settings.amsOnlyForPrints = false
        XCTAssertEqual(store.printSpools.count, 3)              // switched off: everything again
    }
}

final class EditPrintTests: XCTestCase {
    @MainActor private func setup() -> (Store, Spool, PrintEntry) {
        let store = Store(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("e-\(UUID()).json"))
        var s = Spool(); s.remainingG = 500; s.sizeG = 1000; store.add([s])
        let e = store.logUsage(name: "Benchy", items: [(s.id, 20)], seconds: 600)!
        return (store, s, e)
    }
    @MainActor func testChangingGramsAdjustsTheSpool() {
        let (store, s, e) = setup()
        XCTAssertEqual(store.spool(s.id)?.remainingG, 480)
        store.editPrint(id: e.id, name: "Benchy v2", at: e.at, seconds: 900, grams: [35])
        XCTAssertEqual(store.spool(s.id)?.remainingG, 465)
        XCTAssertEqual(store.prints.first?.items.first?.grams, 35)
        XCTAssertEqual(store.prints.first?.name, "Benchy v2")
        XCTAssertEqual(store.prints.first?.seconds, 900)
        XCTAssertEqual(store.spool(s.id)?.jobs?.first?.name, "Benchy v2")
        XCTAssertEqual(store.spool(s.id)?.jobs?.first?.grams, 35)
        store.editPrint(id: e.id, name: "Benchy v2", at: e.at, seconds: 900, grams: [10])
        XCTAssertEqual(store.spool(s.id)?.remainingG, 490)      // gave 25 g back
    }
    @MainActor func testZeroGramsRemovesThePrint() {
        let (store, s, e) = setup()
        store.editPrint(id: e.id, name: "Benchy", at: e.at, seconds: nil, grams: [0])
        XCTAssertTrue(store.prints.isEmpty)
        XCTAssertEqual(store.spool(s.id)?.remainingG, 500)
        XCTAssertTrue(store.spool(s.id)?.jobs?.isEmpty ?? true)
    }
}

