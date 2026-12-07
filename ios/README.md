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

## NFC notes
- Use NTAG215/216 stickers (504/888 bytes). Our two-record message is about 150 bytes.
- Bambu Lab's built-in RFID tags are Mifare Classic, which iOS can't read or write. Prusa's OpenPrintTag uses ISO 15693 and isn't supported yet.
- Tapping a tag with the phone's home screen (background tag reading) needs a universal-link URL on a domain you own. For now, scan from inside the app.
