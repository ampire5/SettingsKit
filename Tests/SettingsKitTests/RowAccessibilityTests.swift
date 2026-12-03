import AppKit
import SwiftUI
import Testing
@testable import SettingsKit

@MainActor
struct RowAccessibilityTests {
    @Test func nativeControlsReceiveRowCaptionsAndConditionalFieldsLeaveTheWindow() async throws {
        _ = NSApplication.shared
        let store = MemoryStore(values: ["mode": "fixed", "travel": "5", "name": "Example"])
        let model = SettingsModel(store: store)
        let card = SettingsCard([
            .choice("mode", "Stop mode", [(word: "fixed", title: "Fixed"), (word: "adaptive", title: "Adaptive")],
                    description: "How the gesture stops.", nested: [
                        .number("travel", "Travel", unit: "pt", description: "Distance to release."),
                    ], off: ["fixed"], hidesInactiveNested: true),
            .text("name", "Profile name", description: "Choose a name."),
        ])
        let page = SettingsPage("controls", "Controls", symbol: "gear", sections: [SettingsSection("Values", [card])])
        model.register([page])
        let host = NSHostingView(rootView: CardView(card: card)
            .environment(model).environment(SettingsUIState(pages: [page], page: page.id)))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 320),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.orderOut(nil) }

        func controls() -> [NSControl] {
            func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
            window.layoutIfNeeded()
            return descendants(host).compactMap { $0 as? NSControl }
        }

        let popup = try #require(controls().compactMap { $0 as? NSPopUpButton }.first)
        #expect(popup.accessibilityLabel() == "Stop mode")
        #expect(popup.accessibilityHelp() == "How the gesture stops.")
        #expect(popup.numberOfItems == 1)
        let name = try #require(controls().first { $0.accessibilityLabel() == "Profile name" })
        #expect(name.accessibilityHelp() == "Choose a name.")
        #expect(!controls().contains { $0.accessibilityLabel() == "Travel (pt)" })

        store.validator = { value, key in key == "name" && value.isEmpty ? "Enter a profile name." : nil }
        model.updateDraft("name", "")
        model.commit("name")
        try await Task.sleep(for: .milliseconds(50))
        #expect(name.accessibilityHelp() == "Enter a profile name.")

        model.set("mode", "adaptive")
        try await Task.sleep(for: .milliseconds(50))
        let travel = try #require(controls().first { $0.accessibilityLabel() == "Travel (pt)" })
        #expect(travel.accessibilityHelp() == "Distance to release.")
        model.set("mode", "fixed")
        try await Task.sleep(for: .milliseconds(50))
        #expect(!controls().contains { $0.accessibilityLabel() == "Travel (pt)" })
    }
}
