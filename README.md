# SettingsKit

Developer guide: [architecture and code map](docs/architecture.md).

A SwiftUI settings window for macOS apps (Loupe and FrameScrub), laid out after IINA 1.5's settings: a sidebar with a search field, pages with SF Symbols and the sub-sections of the open page, and on the right cards of rows — switches, pop-ups, number and text fields, chevron rows that open in place, nested rows. Changes apply at once, with no Apply button. Own code; IINA served only as the visual reference.

An app describes its pages as data (`SettingsPage` → `SettingsSection` → `SettingsCard` → `SettingsRow`, built with `.toggle(…)`, `.choice(…)`, `.number(…)`, `.slider(…)`, `.text(…)`, `.flags(…)`, `.button(…)`, `.group(…)`), supplies a `SettingsStore` — the key/value source of truth, for example a config file: `value(forKey:)`, `defaultValue(forKey:)`, `validate(_:forKey:)`, `setValue(_:forKey:)`, posting `.settingsStoreDidChange` for every change, its own writes included — and opens a `SettingsWindowController(pages:model:autosaveName:lastPageDefaultsKey:style:)` over a `SettingsModel(store:)`. `style` is `.glass` by default (an inset Liquid Glass sidebar with a dark veil) or `.plain` (the stock sidebar). Both styles use opaque settings cards.

![Loupe's Mouse & Trackpad page in the glass style](https://raw.githubusercontent.com/ampire5/Loupe/main/docs/images/settings-mouse.webp)

What else is in the box:

- **Fast page switches**: a page is built once, in pieces of a few rows per run loop turn (it shows at once and fills
  in below), and kept: going back to it only shows it again. The sidebar is plain rows, not a `List`.

- **Row types** beyond the basics: `.color(…)` (one or more colour wells over `#rrggbb[,#rrggbb]`, with named values
  such as `light` shown in the wells), `.icon(…)` (the current picture with Choose…, which opens a searchable grid of
  `IconChoice`s in a popover; thumbnails are made from the files at their size, off the main thread; `current:` finds
  the row's one picture without reading every choice), and `.custom(…)` (a view
  of the app's own filling a card; the window's search asks its `searchTexts` on every query).
- **Key-binding editor**: `KeyBindingTable(source:mouse:note:)` is a table (an `NSTableView`) of keyboard or mouse bindings with a
  filter field, «+» / «−», an edit sheet with a key recorder, «Restore Built-in» and Delete. The app supplies a
  `KeyBindingSource` (rows, actions, mouse buttons and press kinds, `keyToken(for:)`, `bind`, `remove`,
  `restoreBuiltIn`); its `conflict(input:)` names the action an input does now, and the sheet shows «Replaces: …»
  before a binding takes it over; `stepRule(for:)` sets the step an action takes (`KeyBindingStep`: a range, a
  default, whether it may be negative; 0.01–1 either way by default). Put the table in a `.custom` row.
- **Per-folder overrides**: a store that knows folder values implements `folderOverride(forKey:)` and
  `clearFolderOverride(forKey:)` (both have empty defaults). A row whose key the current folder sets shows «This
  folder: <value>» with a «Use Default» button, which calls `SettingsModel.clearFolderOverride(_:)`; call
  `refreshFolderOverrides()` when the current folder changes. A store with more levels (a file, a parent folder)
  implements `override(forKey:)` instead, returning a `SettingsOverride` with the level's label («This file»,
  «Folder Shoot»), symbol and tooltip; «Use Default» then drops that level's value.
- **Back to defaults**: a row's context menu has «Reset to Default» (`SettingsModel.reset(_:)`); a changed row shows a
  dot by its title. Below a page with keys, «Reset Page to Defaults…» asks, then resets the page's changed keys in one
  `removeValues(forKeys:)` call. Its default writes each key's default value; a store that can drop a key should
  implement it, so a default that depends on the machine keeps following it.
- **Programmatic control** on `SettingsWindowController`: `show(page:)`, `search(_:)` (fills the search field),
  `expand(_:)` (opens a `.group` or `.flags` row by its id), `endEditing()` (commit a field before quitting).
- **Two styles**: `SettingsStyle.glass` (default) and `.plain`.

`swift run settings-demo` shows a sample (`--page <id>`, `--search <text>`, `--expand <row id>`, `--light`,
`--style plain|glass`).

Requirements: macOS 26+, swift-tools 6.2 (the target builds in the Swift 6 language mode).

## Make controls easy to find

Use `CheatSheetView` for a searchable Keys and Gestures overlay. Supply a `Sheet` to `show(_:)`, refresh it with `update(_:)` when bindings change and call `focusSearch()` to start typing. Version 0.10 exposes setting names to accessibility tools and hides inactive nested controls.

```mermaid
flowchart LR
    A[SettingsPage] --> B[SettingsSection]
    B --> C[SettingsCard]
    C --> D[SettingsRow]
    D <-->|Read and edit| E[SettingsStore]
```

[Roadmap](ROADMAP.md)

## Usage

```swift
import AppKit
import SettingsKit

@MainActor final class DefaultsStore: SettingsStore {
    private let defaults = ["show-hidden": "no", "thumbnail-size": "160", "background": "#1e1e1e"]

    func value(forKey key: String) -> String? { UserDefaults.standard.string(forKey: key) }
    func defaultValue(forKey key: String) -> String { defaults[key] ?? "" }
    func validate(_ value: String, forKey key: String) -> String? {
        if key == "thumbnail-size", !(Double(value).map { (40...480).contains($0) } ?? false) { return "40–480" }
        return nil
    }
    func setValue(_ value: String, forKey key: String) throws {
        UserDefaults.standard.set(value, forKey: key)
        NotificationCenter.default.post(name: .settingsStoreDidChange, object: self, userInfo: ["keys": [key]])
    }
}

let pages = [
    SettingsPage("general", "General", symbol: "gearshape", sections: [
        SettingsSection("Browser", rows: [
            .toggle("show-hidden", "Show hidden files", symbol: "eye"),
            .number("thumbnail-size", "Thumbnail size", unit: "pt", step: 20, symbol: "square.grid.2x2"),
            .color("background", "Background", symbol: "square.fill"),
        ]),
    ]),
]
let store = DefaultsStore()
let controller = SettingsWindowController(pages: pages, model: SettingsModel(store: store),
                                          autosaveName: "Settings", lastPageDefaultsKey: "SettingsLastPage")
controller.show(page: nil)
```

### Icon picker window

A grid of the app's available icons to pick the Dock icon from, for a menu item such as View › App Icon…: the same
grid as the `.icon` row's popover. A click (or the arrow keys and Return) applies the choice at once (the app sets
`NSApp.applicationIconImage` and saves the value); the search field filters by name; choices are grouped by their
`section`; with a `folder`, Show in Finder, Add… and dropping pictures on the grid copy them there, and the grid
reloads when the folder changes. Esc closes it.

```swift
let picker = IconPickerWindowController(title: "App Icon",
                                        choices: { myIconChoices() },        // [IconChoice(word:file:section:)]
                                        folder: myIconsFolder,
                                        current: { settings.appIcon },
                                        onPick: { settings.appIcon = $0 })
picker.show()
```

Keep `controller` alive. The model refreshes only the keys a store lists in `.settingsStoreDidChange`, posted with the
store as `object` for every change, the store's own writes included.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/ampire5/SettingsKit.git", from: "0.10.0"),
],
// in your target:
dependencies: [.product(name: "SettingsKit", package: "SettingsKit")]
```

Used by [Loupe](https://github.com/ampire5/Loupe) and [FrameScrub](https://github.com/ampire5/FrameScrub).

## Issues and contributions

Bug reports and pull requests are welcome at [github.com/ampire5/SettingsKit/issues](https://github.com/ampire5/SettingsKit/issues).
Please run `swift test` before sending a change.

## License

MIT — see [LICENSE](LICENSE).
