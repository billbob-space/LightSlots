import LightSlotsCore
import SwiftUI

@main
struct LightSlotsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("steppedCurves") private var steppedCurves = false

    private var model: AppModel { delegate.model }

    var body: some Scene {
        Window("LightSlots", id: "main") {
            RootView().environment(model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Program") { model.addProgram(named: String(localized: "Program")) }
                    .keyboardShortcut("n").disabled(!model.canAddProgram)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { undo("undo:", else: model.undo) }.keyboardShortcut("z")
                Button("Redo") { undo("redo:", else: model.redo) }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
                Toggle("Curves in 30-minute Steps", isOn: $steppedCurves)
            }
            CommandGroup(replacing: .appInfo) {
                Button("About LightSlots") {
                    NSApp.orderFrontStandardAboutPanel(options: [
                        .credits: NSAttributedString(string: String(
                            localized: "Community project, not affiliated with any lamp or controller maker.")),
                    ])
                }
            }
        }
    }

    /// Text fields keep their own history.
    private func undo(_ selector: String, else action: () -> Void) {
        if NSApp.keyWindow?.firstResponder is NSText {
            NSApp.sendAction(Selector(selector), to: nil, from: nil)
        } else {
            action()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(
        store: LibraryStore(file: .applicationSupportDirectory.appending(path: "LightSlots/library.json")),
        secrets: KeychainStore())

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.running != nil else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = String(localized: "Quit while an operation is running?")
        alert.informativeText = String(localized: "The device may be left with an incomplete operation.")
        alert.addButton(withTitle: String(localized: "Keep Running"))
        alert.addButton(withTitle: String(localized: "Quit"))
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        guard model.running == .preview else { return .terminateNow }
        // Leaves time for the closing frame.
        model.stopPreview()
        Task {
            while model.running != nil { try? await Task.sleep(for: .milliseconds(50)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
