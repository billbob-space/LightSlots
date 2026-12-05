import Testing
import TC421Kit
@testable import LightSlotsCore

@Suite struct SlotEditorTests {
    func editor(_ level: (Int, Int) -> Int = { _, _ in 0 }) throws -> SlotEditor {
        SlotEditor(slots: try (0..<48).map { row in try Slot((0..<5).map { level(row, $0) }) })
    }

    @Test func typingReplacesTheCellAndMovesDown() throws {
        var editor = try editor()
        editor.select(row: 16, column: 2)
        for digit in "75" { editor.type(digit) }
        #expect(editor.entry == "75")
        let accepted = editor.commit()
        #expect(accepted)
        #expect(editor.slots[16].levels == [0, 0, 75, 0, 0])
        #expect(editor.entry == nil)
    }

    @Test func aValueAboveOneHundredIsRefusedAndThePreviousOneKept() throws {
        var editor = try editor { _, _ in 33 }
        editor.select(row: 18, column: 1)
        for digit in "120" { editor.type(digit) }
        let accepted = editor.commit()
        #expect(!accepted)
        #expect(editor.refusal == "120")
        #expect(editor.entry == "120")
        #expect(editor.slots[18].levels[1] == 33)
        editor.cancelEntry()
        #expect(editor.refusal == nil && editor.entry == nil)
    }

    @Test func aRefusedValueBlocksMovingAway() throws {
        var editor = try editor()
        for digit in "101" { editor.type(digit) }
        editor.move(rows: 1)
        #expect(editor.row == 0 && editor.refusal == "101")
        editor.select(row: 9, column: 0)
        #expect(editor.row == 0)
    }

    @Test func movingStaysInsideTheTable() throws {
        var editor = try editor()
        editor.move(rows: -1)
        editor.move(columns: -1)
        #expect(editor.row == 0 && editor.column == 0)
        editor.select(row: 47, column: 4)
        editor.move(rows: 1)
        editor.move(columns: 1)
        #expect(editor.row == 47 && editor.column == 4)
    }

    @Test func tabWrapsToTheNextAndPreviousRow() throws {
        var editor = try editor()
        editor.select(row: 3, column: 4)
        editor.tab(forward: true)
        #expect(editor.row == 4 && editor.column == 0)
        editor.tab(forward: false)
        #expect(editor.row == 3 && editor.column == 4)
    }

    @Test func extendingKeepsTheAnchor() throws {
        var editor = try editor()
        editor.select(row: 16, column: 0)
        editor.select(row: 20, column: 0, extending: true)
        #expect(editor.selectedRows == 16...20)
        editor.move(rows: -6, extending: true)
        #expect(editor.selectedRows == 14...16)
    }

    @Test func rampFillsEachChannelBetweenTheEnds() throws {
        var editor = try editor { row, column in row == 0 ? 0 : (row == 4 ? [80, 65, 0, 3, 100][column] : 7) }
        editor.select(row: 0, column: 0)
        #expect(!editor.canRamp)
        editor.select(row: 4, column: 0, extending: true)
        #expect(editor.canRamp)
        editor.ramp()
        #expect(editor.slots[2].levels == [40, 33, 0, 2, 50])
        #expect(editor.slots[0].levels == [0, 0, 0, 0, 0])
        #expect(editor.slots[4].levels == [80, 65, 0, 3, 100])
        #expect(editor.slots[5].levels == [7, 7, 7, 7, 7])
    }

    @Test func clearingTouchesOnlyTheColumnOfTheSelection() throws {
        var editor = try editor { _, _ in 9 }
        editor.select(row: 1, column: 2)
        editor.select(row: 2, column: 2, extending: true)
        editor.clear()
        #expect(editor.slots[1].levels == [9, 9, 0, 9, 9])
        #expect(editor.slots[2].levels == [9, 9, 0, 9, 9])
        #expect(editor.slots[3].levels == [9, 9, 9, 9, 9])
    }

    @Test func copiedRowsCanBePastedElsewhere() throws {
        var editor = try editor { row, column in row == 1 ? column + 1 : 0 }
        editor.select(row: 1, column: 0)
        let text = editor.copiedText
        #expect(text == "1\t2\t3\t4\t5")
        editor.select(row: 40, column: 0)
        try editor.paste(text)
        #expect(editor.slots[40].levels == [1, 2, 3, 4, 5])
    }

    @Test func pasteAcceptsASpreadsheetWithTimesPercentsAndWindowsLines() throws {
        var editor = try editor()
        try editor.paste("08:00\t10 %\t20%\t30\t40\t50\r\n08:30\t11\t21\t31\t41\t51\r\n")
        #expect(editor.slots[0].levels == [10, 20, 30, 40, 50])
        #expect(editor.slots[1].levels == [11, 21, 31, 41, 51])
        #expect(editor.selectedRows == 0...1)
    }

    @Test(arguments: ["", "1\t2", "1\t2\t3\t4\t101", "1\t2\t3\t4\tx", "1\t2\t3\t4\t5\t6\t7"])
    func anInvalidPasteChangesNothing(_ text: String) throws {
        var editor = try editor { _, _ in 5 }
        let before = editor.slots
        #expect(throws: PasteError.self) { try editor.paste(text) }
        #expect(editor.slots == before)
    }

    @Test func aPasteThatOverflowsTheDayIsRefused() throws {
        var editor = try editor()
        editor.select(row: 47, column: 0)
        #expect(throws: PasteError.tooManyRows) { try editor.paste("1\t1\t1\t1\t1\n2\t2\t2\t2\t2") }
    }
}
