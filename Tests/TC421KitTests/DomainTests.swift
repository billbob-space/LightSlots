import Foundation
import Testing
@testable import TC421Kit

@Suite struct DomainTests {
    @Test func nameIsTrimmedAndLimitedToTwelveBytes() throws {
        #expect(try ProgramName("  Mode.1 ").description == "Mode.1")
        #expect(try ProgramName("123456789012").bytes.count == 12)
        #expect(throws: ValidationError.tooLong(bytes: 13, limit: 12)) { try ProgramName("1234567890123") }
        #expect(throws: ValidationError.empty) { try ProgramName("   ") }
    }

    @Test func limitCountsBytesNotCharacters() throws {
        #expect(try ProgramName("éééééé").bytes.count == 12)
        #expect(throws: ValidationError.tooLong(bytes: 13, limit: 12)) { try ProgramName("éééééé1") }
        #expect(throws: ValidationError.tooLong(bytes: 16, limit: 12)) { try ProgramName("🌞🌞🌞🌞") }
    }

    @Test func controlCharactersAreRefused() {
        #expect(throws: ValidationError.controlCharacter) { try ProgramName("a\u{0}b") }
        #expect(throws: ValidationError.controlCharacter) { try WiFiText("net\nwork") }
    }

    @Test func wifiTextKeepsSpacesAndRefusesThirtyThreeBytes() throws {
        #expect(try WiFiText(" pass ").string == " pass ")
        #expect(try WiFiText(String(repeating: "a", count: 32)).bytes.count == 32)
        #expect(throws: ValidationError.tooLong(bytes: 33, limit: 32)) {
            try WiFiText(String(repeating: "a", count: 33))
        }
    }

    @Test func deviceIDNeedsTwelveBytes() throws {
        #expect(try DeviceID("AABBCCDDEEFF").description == "AABBCCDDEEFF")
        let binary = try DeviceID(bytes: Array(0x80...0x8B))
        #expect(binary.description == "808182838485868788898A8B")
        #expect(try DeviceID(binary.description) == binary)
        #expect(throws: ValidationError.malformedDeviceID) { try DeviceID("ZZ8182838485868788898A8B") }
        #expect(throws: ValidationError.malformedDeviceID) { try DeviceID("AABB") }
    }

    @Test func slotNeedsFiveLevelsWithinRange() throws {
        #expect(try Slot([0, 25, 50, 75, 100]).levels == [0, 25, 50, 75, 100])
        #expect(throws: ValidationError.channelCount(4)) { try Slot([0, 0, 0, 0]) }
        #expect(throws: ValidationError.levelOutOfRange(101)) { try Slot([0, 0, 0, 0, 101]) }
        #expect(throws: ValidationError.levelOutOfRange(-1)) { try Slot([-1, 0, 0, 0, 0]) }
    }

    @Test func programNeedsFortyEightSlots() throws {
        let slot = try Slot([1, 2, 3, 4, 5])
        #expect(throws: ValidationError.slotCount(47)) {
            try Program(name: "A", slots: Array(repeating: slot, count: 47))
        }
        #expect(throws: ValidationError.iconOutOfRange(10)) {
            try Program(name: "A", icon: 10, slots: Array(repeating: slot, count: 48))
        }
    }

    @Test func programSurvivesJSONAndRejectsInvalidFiles() throws {
        let program = try Program(name: "Day", icon: 3, slots: Array(repeating: Slot([1, 2, 3, 4, 5]), count: 48))
        let data = try JSONEncoder().encode(program)
        #expect(try JSONDecoder().decode(Program.self, from: data) == program)

        let bad = #"{"name":"Day","slots":[[0,0,0,0,101]]}"#
        #expect(throws: (any Error).self) { try JSONDecoder().decode(Program.self, from: Data(bad.utf8)) }
    }

    @Test(arguments: [("aquarium", true), ("ABCDEFGHI", true), ("ABCDEFGHIJ", false), ("Récif", false), ("A~ !", true)])
    func knowsWhichNamesTheControllerAccepts(name: String, accepted: Bool) throws {
        #expect(try ProgramName(name).isAcceptedByController == accepted)
    }
}
