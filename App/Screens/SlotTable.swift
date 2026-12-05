import LightSlotsCore
import SwiftUI
import TC421Kit

struct SlotTable: View {
    @Environment(AppModel.self) private var model
    let editor: SlotEditor
    @Binding var pasteMessage: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(0..<Limits.slotCount, id: \.self) { row($0).id($0) }
                    }
                }
                .onAppear { proxy.scrollTo(editor.row, anchor: .center) }
                .onChange(of: editor.row) { proxy.scrollTo(editor.row) }
                .onChange(of: model.previewSlot) {
                    if let slot = model.previewSlot { proxy.scrollTo(slot, anchor: .center) }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border) }
        .focusable(!model.isEditingLocked)
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat]) { press($0) }
        .onCopyCommand {
            [NSItemProvider(object: editor.copiedText as NSString)]
        }
        .onPasteCommand(of: [.utf8PlainText, .plainText]) { _ in pasteMessage = SlotClipboard.paste(into: model) }
        .onAppear { isFocused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Table of slots, 48 rows, 5 channels"))
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("Start").padding(.leading, 10).frame(width: 62, alignment: .leading)
            ForEach(Channel.all, id: \.self) { index in
                let isHidden = model.hiddenChannels.contains(index)
                HStack(spacing: 4) {
                    ChannelKey(index: index, color: Channel.color(index), background: Theme.window, showsLine: false)
                        .opacity(isHidden ? 0.35 : 1)
                    ChannelLabel(index: index)
                    if isHidden { Image(systemName: "eye.slash").font(.system(size: 8)).padding(.leading, -2) }
                }
                .foregroundStyle(isHidden ? Theme.secondary : Theme.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
        .frame(height: 30)
        .background(Theme.list)
        .overlay(alignment: .bottom) { Theme.border.frame(height: 1) }
        .accessibilityHidden(true)
    }

    private func row(_ index: Int) -> some View {
        let isSelected = model.previewSlot.map { $0 == index } ?? editor.selectedRows.contains(index)
        return HStack(spacing: 0) {
            Text(verbatim: Hours.text(index)).monospacedDigit()
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                .padding(.leading, 10).frame(width: 62, alignment: .leading)
            ForEach(Channel.all, id: \.self) { cell(index, $0) }
        }
        .frame(height: 28)
        .background {
            if isSelected { SelectionBackground() } else if index % 2 == 1 { Theme.zebra }
        }
    }

    private func cell(_ row: Int, _ column: Int) -> some View {
        let level = Int(editor.slots[row].levels[column])
        let isActive = editor.row == row && editor.column == column
        let entry = isActive ? editor.entry : nil
        let isRefused = isActive && editor.refusal != nil
        let isHidden = model.hiddenChannels.contains(column)
        return Text(verbatim: entry ?? "\(level)").monospacedDigit()
            .fontWeight(isRefused ? .semibold : .regular)
            .foregroundStyle(isRefused ? Theme.danger : (isHidden ? Theme.secondary : Theme.text))
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .background {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Channel.color(column).opacity(isHidden ? 0.08 : 0.2))
                        .frame(width: max(0, proxy.size.width - 8) * Double(level) / 100, height: 14)
                        .offset(x: 4, y: 7)
                }
                .opacity(entry == nil ? 1 : 0)
            }
            .background { if entry != nil { Theme.field } }
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(isRefused ? Theme.danger : Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isFocused = true
                let isExtending = NSEvent.modifierFlags.contains(.shift)
                model.edit { $0.select(row: row, column: column, extending: isExtending) }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("\(Hours.text(row)), \(Channel.spokenName(column))"))
            .accessibilityValue(Text("\(level) %"))
            .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 1 : -1
                model.edit { $0.set(level + step, row: row, column: column) }
            }
    }

    private func press(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) || press.key.isArrow else { return .ignored }
        let isShifted = press.modifiers.contains(.shift)
        let jump = press.modifiers.contains(.command) ? Limits.slotCount : 1
        switch press.key {
        case .upArrow: model.edit { $0.move(rows: -jump, extending: isShifted) }
        case .downArrow: model.edit { $0.move(rows: jump, extending: isShifted) }
        case .leftArrow: model.edit { $0.move(columns: -1, extending: isShifted) }
        case .rightArrow: model.edit { $0.move(columns: 1, extending: isShifted) }
        case .return: model.edit { $0.move(rows: isShifted ? -1 : 1) }
        case .tab: model.edit { $0.tab(forward: !isShifted) }
        case .escape: model.edit { $0.cancelEntry() }
        case .delete, .deleteForward: model.edit { $0.deleteBackward() }
        default:
            // Shift-Tab arrives as a back-tab character.
            if press.characters == "\u{19}" {
                model.edit { $0.tab(forward: false) }
                return .handled
            }
            guard let character = press.characters.first, character.isASCII, character.isNumber else { return .ignored }
            model.edit { $0.type(character) }
        }
        return .handled
    }
}

private extension KeyEquivalent {
    var isArrow: Bool { [.upArrow, .downArrow, .leftArrow, .rightArrow].contains(self) }
}
