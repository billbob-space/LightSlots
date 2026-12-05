import Foundation
import TC421Kit

public enum PasteError: Error, Equatable, Sendable {
    case unreadable
    case tooManyRows
}

/// Spreadsheet-like editing of the 48 slots: cursor, selection, typed entry.
public struct SlotEditor: Equatable, Sendable {
    public private(set) var slots: [Slot]
    public private(set) var row = 0
    public private(set) var column = 0
    public private(set) var entry: String?
    /// The typed value that was not accepted.
    public private(set) var refusal: String?
    private var anchor = 0

    public init(slots: [Slot]) { self.slots = slots }

    public var selectedRows: ClosedRange<Int> { min(anchor, row)...max(anchor, row) }
    public var canRamp: Bool { selectedRows.count > 1 && entry == nil }

    /// Keeps the selection when the slots change from outside (undo).
    public mutating func replace(_ slots: [Slot]) {
        self.slots = slots
        cancelEntry()
    }

    // MARK: Selection

    public mutating func select(row: Int, column: Int, extending: Bool = false) {
        guard commit() else { return }
        self.row = min(max(row, 0), Limits.slotCount - 1)
        self.column = min(max(column, 0), Limits.channelCount - 1)
        if !extending { anchor = self.row }
    }

    public mutating func selectAll() {
        guard commit() else { return }
        anchor = 0
        row = Limits.slotCount - 1
    }

    public mutating func move(rows: Int = 0, columns: Int = 0, extending: Bool = false) {
        select(row: row + rows, column: column + columns, extending: extending)
    }

    public mutating func tab(forward: Bool) {
        let cell = row * Limits.channelCount + column + (forward ? 1 : -1)
        guard (0..<Limits.slotCount * Limits.channelCount).contains(cell) else {
            _ = commit()
            return
        }
        select(row: cell / Limits.channelCount, column: cell % Limits.channelCount)
    }

    // MARK: Entry

    public mutating func type(_ character: Character) {
        guard character.isASCII, character.isNumber, (entry ?? "").count < 3 else { return }
        entry = (entry ?? "") + String(character)
        refusal = nil
    }

    public mutating func deleteBackward() {
        guard let entry else {
            clear()
            return
        }
        self.entry = String(entry.dropLast())
        refusal = nil
    }

    public mutating func cancelEntry() {
        entry = nil
        refusal = nil
    }

    /// False when the entry is refused; it then stays in place.
    @discardableResult
    public mutating func commit() -> Bool {
        guard let entry else { return true }
        guard !entry.isEmpty else {
            cancelEntry()
            return true
        }
        guard let value = Int(entry), set(value, row: row, column: column) else {
            refusal = entry
            return false
        }
        cancelEntry()
        return true
    }

    /// False when the value is out of range.
    @discardableResult
    public mutating func set(_ value: Int, row: Int, column: Int) -> Bool {
        var levels = slots[row].levels.map(Int.init)
        levels[column] = value
        guard let slot = try? Slot(levels) else { return false }
        slots[row] = slot
        return true
    }

    // MARK: Actions on the selection

    public mutating func clear() {
        for row in selectedRows { set(0, row: row, column: column) }
    }

    public mutating func ramp() {
        guard canRamp else { return }
        let first = selectedRows.lowerBound, last = selectedRows.upperBound
        let from = slots[first].levels.map(Double.init), to = slots[last].levels.map(Double.init)
        for row in selectedRows {
            let ratio = Double(row - first) / Double(last - first)
            for column in 0..<Limits.channelCount {
                let value = from[column] + (to[column] - from[column]) * ratio
                set(Int(value.rounded()), row: row, column: column)
            }
        }
    }

    public var copiedText: String {
        slots[selectedRows].map { $0.levels.map(String.init).joined(separator: "\t") }.joined(separator: "\n")
    }

    /// Accepts 5 tabulated values per line, optionally preceded by a time. All or nothing.
    public mutating func paste(_ text: String) throws(PasteError) {
        let lines = text.split(whereSeparator: \.isNewline)
        guard !lines.isEmpty else { throw .unreadable }
        var pasted: [Slot] = []
        for line in lines {
            var fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.count == Limits.channelCount + 1, fields[0].contains(":") { fields.removeFirst() }
            let values = fields.compactMap { field in
                Int(field.hasSuffix("%") ? field.dropLast().trimmingCharacters(in: .whitespaces) : field)
            }
            guard values.count == fields.count, let slot = try? Slot(values) else { throw .unreadable }
            pasted.append(slot)
        }
        let start = selectedRows.lowerBound
        guard start + pasted.count <= Limits.slotCount else { throw .tooManyRows }
        cancelEntry()
        slots.replaceSubrange(start..<start + pasted.count, with: pasted)
        anchor = start
        row = start + pasted.count - 1
    }
}
