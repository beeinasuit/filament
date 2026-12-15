# Spoolrack (native iOS)

A native SwiftUI rewrite of the Filament Inventory web app. Your spools hang on a wall rack, like a shelf of filament, and each one shows how much is left.

- **Rack home screen.** Spools sit side-on on rods in rainbow order (reds → blues → purples → whites/grays/blacks). Each spool's colored body is the real wound diameter. It shrinks as filament is used, area-based, so a nearly empty spool is mostly bare hub. Scroll down for more rows. Tap a spool for details.
- **NFC tags.** Open a spool → *Write NFC tag*. Each tag holds a `spoolrack://spool/<id>` URI plus an [OpenSpool](https://github.com/spuder/OpenSpool) JSON record (brand, type, color, temps). The toolbar's scan button reads a tag and opens the spool. An OpenSpool tag from elsewhere opens *Add spool* prefilled.
- **Weigh it.** Weigh the whole spool, subtract the empty-spool weight (plastic ≈ 230 g, Bambu plastic ≈ 250 g, Prusament ≈ 195 g, cardboard ≈ 150 g, bare refill core ≈ 40 g), and the app sets the remaining grams. It can remember your measured empty weight per spool. Guide: menu → *How to weigh a spool*.
- **Spool style.** Settings → Spool style: white, black or cardboard. It changes the flanges on the rack and swaps the app icon to match (three alternate icons).
- Also: low-stock warnings, AMS slots, print log with undo, wish list, search/sort/type filters, JSON export/import. It imports the web app's backup JSON.

## Build
Requires Xcode 15+ (iOS 17) on a Mac. Not built or run in the environment that wrote it, so expect to fix a compile error or two on first build.
```
brew install xcodegen
cd ios && xcodegen generate && open Spoolrack.xcodeproj
```
Set your team in the target's Signing settings. NFC needs a paid developer account and a real device (the simulator has no NFC). Change the bundle ID `com.beeinasuit.spoolrack` if you like.

Regenerate the icons with `python3 tools/make_icon.py <white|black|cardboard> <out.png>` (needs Pillow and numpy).

## Widgets
- **Live Activity.** Start a print and it shows on the Lock Screen and in the Dynamic Island: the hamster running in its spool, the job name, a progress bar and the time left. When the estimated time is up it switches to *Done*. Finish or Cancel in the app removes it. iOS ends a Live Activity after 8 hours, so very long prints drop off the Lock Screen before they're done (the notification still goes off).
- **Home Screen widget** (small and medium, called *Print status*). The running print with a live progress bar, or, when nothing is printing, the smiling hamster with your spool count, kilos left and low spools. Tap it to open the app; once a print is done that opens *Finish print*.
- The app and the widget share data through the App Group `group.com.beeinasuit.spoolrack`. With automatic signing Xcode registers it; if signing complains, add the *App Groups* capability with that group to both the Spoolrack and SpoolrackWidget targets.

## NFC notes
- Use NTAG215/216 stickers (504/888 bytes). Our two-record message is about 150 bytes.
- Bambu Lab's built-in RFID tags are Mifare Classic, which iOS can't read or write. Prusa's OpenPrintTag uses ISO 15693 and isn't supported yet.
- Tapping a tag with the phone's home screen (background tag reading) needs a universal-link URL on a domain you own. For now, scan from inside the app.

## Sharing a print from MakerWorld (and other slicers)
Spoolrack appears in the share sheet for `.3mf` and `.gcode` files. In the MakerWorld app or site, download the print profile (3MF), tap **Share / Open in**, and pick Spoolrack. It reads the slicer's filament estimate per plate (`Metadata/slice_info.config` in a sliced Bambu/Orca 3MF, or the `; filament used [g]` header of a `.gcode`), suggests a spool for each filament by color and type, and logs the print.
- A MakerWorld *link* can't be read: the page has no public API and the numbers load with JavaScript. Use the downloaded file.
- An unsliced project has no gram figures. Spoolrack says so and lets you type them in.

## QR labels
Spool → *QR label*, or menu → *QR labels* for a printable PDF (14 per US Letter page). The QR holds the same `spoolrack://spool/<id>` link as the NFC tag, so the iPhone camera and the in-app scanner both open the spool.

## iCloud sync
Settings → iCloud. The library is a JSON file in the app's iCloud container; edits from every device are merged (newest edit to a spool wins; deletions are remembered). Enable the iCloud capability for container `iCloud.com.beeinasuit.spoolrack` in Xcode.

## Spoolman sync
Settings → Spoolman. Enter your server (`http://192.168.1.20:7912`), turn on *Sync automatically* (it runs a few seconds after you log, retire or weigh a spool, and when you open the app) or tap *Sync now*: spools only on one side are copied across; for spools on both, the most recent change wins. Archived Spoolman spools are the graveyard. Local-network `http://` works; anything else needs `https://`.

## Print costs
Menu → *Print costs*: total spent, cost per print and per gram, a monthly chart, cost by material, and the priciest prints. It needs a price on each spool.
