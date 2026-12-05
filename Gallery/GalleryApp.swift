import LightSlotsCore
import SwiftUI
import TC421Kit
import TC421Simulator

/// Renders every screen to PNG files with a simulated controller. Never touches the network.
@main
struct GalleryApp {
    @MainActor static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let folder = URL(filePath: CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") } ?? NSTemporaryDirectory())
        Task {
            let gallery = Gallery(folder: folder)
            if CommandLine.arguments.contains("-check") { exit(await gallery.checkTyping() ? 0 : 1) }
            await gallery.renderAll()
            exit(0)
        }
        application.run()
    }
}

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

/// Finds the controller, then cannot reach it.
struct UnreachableTransport: Transport {
    let base: SimulatedController
    var incoming: AsyncStream<Datagram> { base.incoming }
    func send(_ bytes: [UInt8], to endpoint: Endpoint) async throws(TransportError) { throw .sendFailed(errno: 64) }
    func broadcast(_ bytes: [UInt8]) async throws(TransportError) { try await base.broadcast(bytes) }
    func close() async { await base.close() }
}

struct NoSecrets: SecretStore {
    func load() -> String? { nil }
    func save(_ secret: String?) {}
}

@MainActor
struct Gallery {
    let folder: URL
    let device = try! DeviceID("AABBCCDDEEFF")

    func model(
        hasNetwork: Bool = true, error: TransportError? = nil, isUnreachable: Bool = false,
        ackTimeout: Duration = .milliseconds(150),
        neighbours: [(id: String, host: String)] = [], _ configure: (inout SimulatedController.Behavior) -> Void = { _ in }
    ) -> AppModel {
        var behavior = SimulatedController.Behavior()
        configure(&behavior)
        let simulator = SimulatedController(identity: device, behavior: behavior)
        var timing = Timing()
        timing.ackTimeout = ackTimeout
        timing.repeatInterval = .milliseconds(10)
        timing.discoveryWindow = .milliseconds(400)
        let model = AppModel(
            store: LibraryStore(file: .temporaryDirectory.appending(path: "gallery-\(UUID().uuidString).json")),
            secrets: NoSecrets(), timing: timing, hasNetwork: { hasNetwork },
            makeTransport: {
                if let error { throw error }
                for neighbour in neighbours {
                    var reply = [UInt8](repeating: 0, count: 64)
                    reply[0] = 0x88
                    reply[2] = 0x17
                    reply.replaceSubrange(4..<16, with: Array(neighbour.id.utf8))
                    let bytes = reply
                    Task {
                        try? await Task.sleep(for: .milliseconds(100))
                        await simulator.inject(bytes, from: neighbour.host)
                    }
                }
                return isUnreachable ? UnreachableTransport(base: simulator) : simulator as any Transport
            })
        model.rename(device, to: "Salon")
        model.setIcon(3, of: device)
        return model
    }

    func addPrograms(_ model: AppModel) {
        let shapes: [(String, Int, Int, Int, [Int])] = [
            ("Recif", 1, 16, 38, [80, 65, 50, 30, 20]), ("Plantes", 2, 14, 34, [70, 70, 40, 20, 10]),
            ("Week-end", 3, 18, 40, [60, 50, 40, 30, 15]),
        ]
        for (name, icon, dawn, dusk, peaks) in shapes {
            let slots = (0..<48).map { i in
                try! Slot(peaks.enumerated().map { c, peak in
                    let night = c == 4 ? 5.0 : 0
                    let high = Double(peak)
                    if i > dawn, i < dawn + 4 { return Int((night + (high - night) * Double(i - dawn) / 4).rounded()) }
                    if i >= dawn + 4, i <= dusk { return peak }
                    if i > dusk, i < dusk + 4 { return Int((night + (high - night) * Double(dusk + 4 - i) / 4).rounded()) }
                    return Int(night)
                })
            }
            try! model.importPrograms(ProgramFile.encode([Program(name: name, icon: icon, slots: slots)]))
        }
        model.select(program: model.library.programs[0].id)
    }

    /// Sends real key events to a window driven by the simulator.
    func checkTyping() async -> Bool {
        let model = model()
        addPrograms(model)
        await model.search()
        let window = KeyWindow(
            contentRect: NSRect(x: 100, y: 100, width: 1280, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
        var isPassing = true
        func expect(_ name: String, _ condition: Bool) {
            print(condition ? "ok  " : "FAIL", name)
            if !condition { isPassing = false }
        }
        func type(_ characters: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) async {
            for phase in [NSEvent.EventType.keyDown, .keyUp] {
                guard let event = NSEvent.keyEvent(
                    with: phase, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: characters,
                    charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) else { return }
                window.sendEvent(event)
            }
            try? await Task.sleep(for: .milliseconds(60))
        }
        func level(_ row: Int, _ column: Int) -> UInt8 { model.library.programs[0].slots[row].levels[column] }

        window.contentView = NSHostingView(rootView: RootView(section: .programs, searchesOnAppear: false).environment(model))
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .milliseconds(700))
        await type("4")
        await type("2")
        await type("\r", code: 36)
        expect("digits and Return", level(0, 0) == 42 && model.editor?.row == 1)
        await type("\t", code: 48)
        expect("Tab", model.editor?.column == 1)
        await type("\u{19}", code: 48, .shift)
        expect("Shift-Tab", model.editor?.column == 0)
        await type("\u{F701}", code: 125, [.shift, .function, .numericPad])
        expect("Shift-Down extends", model.editor?.selectedRows == 1...2)
        await type("\u{F700}", code: 126, [.function, .numericPad])
        for digit in ["1", "2", "0"] { await type(digit) }
        await type("\r", code: 36)
        expect("120 is refused", model.editor?.refusal == "120")
        await type("\u{1B}", code: 53)
        expect("Escape", model.editor?.entry == nil)

        window.contentView = NSHostingView(rootView: RootView(section: .devices, searchesOnAppear: false).environment(model))
        try? await Task.sleep(for: .milliseconds(700))
        guard let name = window.contentView.flatMap({ field(in: $0) }) else {
            expect("name field", false)
            return false
        }
        window.makeFirstResponder(name)
        try? await Task.sleep(for: .milliseconds(200))
        let editor = window.fieldEditor(false, for: name) as? NSTextView
        editor?.selectAll(nil)
        editor?.insertText("Salon d'ét", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(150))
        expect("11 bytes accepted", editor?.string == "Salon d'ét")
        editor?.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(250))
        expect("13 bytes refused whole (\(editor?.string ?? "nil"))", editor?.string == "Salon d'ét")
        await type("\r", code: 36)
        expect("name saved", model.profile(of: device).name == "Salon d'ét")

        let programs = self.model()
        addPrograms(programs)
        window.contentView = NSHostingView(rootView: ProgramSheet(program: programs.library.programs[0]).environment(programs))
        try? await Task.sleep(for: .milliseconds(500))
        guard let programName = window.contentView.flatMap({ field(in: $0) }) else {
            expect("program name field", false)
            return false
        }
        window.makeFirstResponder(programName)
        try? await Task.sleep(for: .milliseconds(200))
        let sheetEditor = window.fieldEditor(false, for: programName) as? NSTextView
        sheetEditor?.selectAll(nil)
        sheetEditor?.insertText("Reef 1234", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(150))
        expect("9 ASCII characters accepted", sheetEditor?.string == "Reef 1234")
        sheetEditor?.insertText("5", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(200))
        expect("a 10th character refused (\(sheetEditor?.string ?? "nil"))", sheetEditor?.string == "Reef 1234")
        sheetEditor?.selectAll(nil)
        sheetEditor?.insertText("Reef", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(150))
        sheetEditor?.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(200))
        expect("an accent refused (\(sheetEditor?.string ?? "nil"))", sheetEditor?.string == "Reef")
        await type("\r", code: 36)
        expect("program name saved", programs.library.programs[0].name.description == "Reef")
        return isPassing
    }

    func field(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap { field(in: $0) }.first
    }

    func renderAll() async {
        for isDark in [false, true] {
            let suffix = isDark ? "-dark" : ""
            func shoot(_ name: String, _ model: AppModel, _ section: Section, width: CGFloat = 1280, height: CGFloat = 800) async {
                await render(
                    RootView(section: section, searchesOnAppear: false).environment(model), name + suffix, isDark,
                    CGSize(width: width, height: height))
            }
            let several = model()
            addPrograms(several)
            await several.search()
            several.edit { $0.select(row: 16, column: 0); $0.select(row: 20, column: 0, extending: true) }
            await shoot("editor-several", several, .programs)
            await shoot("editor-minimum", several, .programs, width: 960, height: 640)
            several.edit { $0.select(row: 16, column: 0) }
            await shoot("editor-one", several, .programs)
            several.hiddenChannels = [2]
            several.edit { $0.select(row: 22, column: 2) }
            await shoot("editor-hidden", several, .programs)
            several.hiddenChannels = []
            several.edit { $0.select(row: 18, column: 1); for c in "120" { $0.type(c) }; $0.commit() }
            await shoot("editor-refused", several, .programs)
            several.edit { $0.cancelEntry() }
            let play = Task { await several.preview() }
            try? await Task.sleep(for: .seconds(3))
            await shoot("editor-preview", several, .programs)
            several.stopPreview()
            await play.value
            several.addProgram(named: String(localized: "Program"))
            await shoot("editor-new", several, .programs)
            await shoot("programs-none", model(), .programs)

            await shoot("devices-one", several, .devices)
            await several.syncClock()
            await shoot("device-clock-done", several, .devices)
            await shoot("device-minimum", several, .devices, width: 960, height: 640)
            let silent = model { $0.silentFrom = 2 }
            addPrograms(silent)
            await silent.search()
            await silent.syncClock()
            await shoot("device-no-answer", silent, .devices)
            let unreachable = model(isUnreachable: true)
            addPrograms(unreachable)
            await unreachable.search()
            await unreachable.syncClock()
            await shoot("device-unreachable", unreachable, .devices)
            let neighbours = model(neighbours: [("AABBCCDDEE01", "10.0.0.12"), ("AABBCCDDEE02", "10.0.0.31")])
            addPrograms(neighbours)
            await neighbours.search()
            await shoot("devices-several", neighbours, .devices)
            let slow = model(ackTimeout: .seconds(1)) { $0.silentFrom = 2 }
            addPrograms(slow)
            await slow.search()
            let clock = Task { await slow.syncClock() }
            try? await Task.sleep(for: .milliseconds(20))
            await shoot("device-busy", slow, .devices)
            await clock.value
            await render(
                RootView(section: .devices, searchesOnAppear: false).environment(several), "device-long-name" + suffix, isDark,
                CGSize(width: 1280, height: 800)
            ) { window, host in
                guard let name = field(in: host) else { return }
                window.makeFirstResponder(name)
                let editor = window.fieldEditor(false, for: name) as? NSTextView
                editor?.selectAll(nil)
                editor?.insertText("Salon d'ét", replacementRange: NSRange(location: NSNotFound, length: 0))
                try? await Task.sleep(for: .milliseconds(200))
                editor?.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
            }
            await render(IconPicker(icons: IconChoice.devices, selected: 3) { _ in }, "icons" + suffix, isDark, nil)
            let full = model()
            addPrograms(full)
            while full.canAddProgram { full.addProgram(named: "Mode") }
            await shoot("programs-full", full, .programs)
            await render(ProgramSheet(program: full.library.programs[0]).environment(full), "sheet-name" + suffix, isDark, nil)
            let halted = model { $0.silentFrom = 60 }
            addPrograms(halted)
            await halted.search()
            await halted.upload()
            await render(UploadSheet(hasStarted: true).environment(halted), "sheet-upload-failed" + suffix, isDark, nil)
            let sent = model()
            addPrograms(sent)
            await sent.search()
            let upload = Task { await sent.upload() }
            try? await Task.sleep(for: .milliseconds(300))
            await render(UploadSheet(hasStarted: true).environment(sent), "sheet-upload-running" + suffix, isDark, nil)
            await upload.value
            await render(UploadSheet(hasStarted: true).environment(sent), "sheet-upload-done" + suffix, isDark, nil)
            let searching = model()
            let pending = Task { await searching.search() }
            try? await Task.sleep(for: .milliseconds(30))
            await shoot("devices-searching", searching, .devices)
            await pending.value
            let none = model { $0.silentFrom = 0 }
            await none.search()
            await shoot("devices-none", none, .devices)
            let denied = model { $0.failSends = 2 }
            await denied.search()
            await shoot("devices-denied", denied, .devices)
            let port = model(error: .portInUse(5000))
            await port.search()
            await shoot("devices-port", port, .devices)
            let offline = model(hasNetwork: false)
            await offline.search()
            await shoot("devices-offline", offline, .devices)

            await render(WiFiSheet(deviceName: "Salon").environment(several), "sheet-wifi" + suffix, isDark, nil)
            await render(WiFiSheet(deviceName: "Salon", isOpen: true).environment(several), "sheet-wifi-open" + suffix, isDark, nil)
            await render(EraseSheet(deviceName: "Salon").environment(several), "sheet-erase" + suffix, isDark, nil)
            await render(UploadSheet().environment(several), "sheet-upload" + suffix, isDark, nil)
            if let first = several.library.programs.first?.id { several.rename(program: first, to: "Récif") }
            await render(UploadSheet().environment(several), "sheet-upload-blocked" + suffix, isDark, nil)
        }
    }

    func render(
        _ view: some View, _ name: String, _ isDark: Bool, _ size: CGSize?,
        act: (NSWindow, NSView) async -> Void = { _, _ in }
    ) async {
        let host = NSHostingView(rootView: view.tint(.accentColor))
        let frame = NSRect(origin: .zero, size: size ?? host.fittingSize)
        let window = KeyWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.contentView = host
        host.frame = frame
        window.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(250))
        await act(window, host)
        try? await Task.sleep(for: .milliseconds(150))
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        window.appearance?.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: image) }
        try? image.representation(using: .png, properties: [:])?.write(to: folder.appending(path: name + ".png"))
        window.contentView = nil
    }
}
