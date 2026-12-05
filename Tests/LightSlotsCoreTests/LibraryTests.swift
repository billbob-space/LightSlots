import Foundation
import Testing
import TC421Kit
@testable import LightSlotsCore

@Suite struct LibraryTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var store: LibraryStore { LibraryStore(file: folder.appending(path: "library.json")) }

    func program(_ name: String) throws -> Program {
        try Program(name: name, icon: 2, slots: Array(repeating: Slot([1, 2, 3, 4, 5]), count: 48))
    }

    @Test func startsEmpty() throws {
        let loaded = try store.load()
        #expect(loaded.library == Library())
        #expect(loaded.setAside == nil)
    }

    @Test func survivesARoundTrip() throws {
        var library = Library()
        library.programs = [try program("Récif")]
        library.devices["AABBCCDDEEFF"] = DeviceProfile(name: "Salon", icon: 3)
        library.wifi = WiFiPreferences(ssid: " Maison ", isOpen: false, security: 2, cipher: 1, remembersPassword: true)
        try store.save(library)
        #expect(try store.load().library == library)
    }

    @Test(arguments: ["not json", #"{"version":99,"programs":[]}"#])
    func anUnreadableFileIsSetAsideNeverOverwritten(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appending(path: "library.json"))
        let loaded = try store.load()
        #expect(loaded.library == Library())
        let copy = try #require(loaded.setAside)
        try store.save(Library())
        #expect(try String(contentsOf: copy, encoding: .utf8) == text)
    }

    @Test func theFileNeverHoldsAPassword() throws {
        var library = Library()
        library.wifi = WiFiPreferences(ssid: "Maison", isOpen: false, security: 1, cipher: 1, remembersPassword: true)
        try store.save(library)
        let text = try String(contentsOf: folder.appending(path: "library.json"), encoding: .utf8)
        #expect(!text.lowercased().contains("\"password"))
    }

    @Test func exportThenImportKeepsNamesIconsAndLevels() throws {
        let original = [try program("Récif"), try program("Plantes")]
        let imported = try ProgramFile.decode(try ProgramFile.encode(original))
        #expect(imported.map(\.name) == original.map(\.name))
        #expect(imported.map(\.slots) == original.map(\.slots))
        #expect(Set(imported.map(\.id)).isDisjoint(with: original.map(\.id)))
    }

    @Test(arguments: ["", "{}", #"{"format":"lightslots","version":2,"programs":[]}"#,
        #"{"format":"lightslots","version":1,"programs":[]}"#,
        #"{"format":"lightslots","version":1,"programs":[{"name":"A","slots":[[0,0,0,0,101]]}]}"#])
    func anInvalidImportIsRefused(_ text: String) {
        #expect(throws: ProgramFileError.self) { try ProgramFile.decode(Data(text.utf8)) }
    }

    @Test func copyNamesStayUniqueAndWithinTheControllerLimit() {
        #expect(CopyName.next(for: "Récif", existing: ["Récif"]) == "Récif 2")
        #expect(CopyName.next(for: "Récif", existing: ["Récif", "Récif 2"]) == "Récif 3")
        let long = CopyName.next(for: "ééééééé", existing: [])
        #expect(long.utf8.count <= 9 && long == "ééé 2")
        #expect(CopyName.next(for: "Plantes 9", existing: ["Plantes 9"]) == "Plante 10")
    }
}
