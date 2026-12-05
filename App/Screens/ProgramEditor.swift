import LightSlotsCore
import SwiftUI
import TC421Kit

struct ProgramEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var isUploading: Bool
    @State private var pasteMessage: String?

    var body: some View {
        if let editor = model.editor {
            VStack(spacing: 0) {
                PaneHeader(
                    title: Text(model.selectedProgram?.name.description ?? ""),
                    subtitle: model.saveFailed ? Text("Not saved: the file cannot be written") : Text("Saved"),
                    symbol: model.saveFailed ? "exclamationmark.triangle" : "checkmark"
                ) {
                    IconButton(label: "Undo", symbol: "arrow.uturn.backward") { model.undo() }.disabled(!model.canUndo)
                    IconButton(label: "Redo", symbol: "arrow.uturn.forward") { model.redo() }.disabled(!model.canRedo)
                    Theme.border.frame(width: 1, height: 20).padding(.horizontal, 6)
                    OperationButtons(isUploading: $isUploading)
                }
                if case .failure(let failure) = model.results[.preview] { previewAlert(failure) }
                CurveScene(editor: editor).padding([.horizontal, .top], 14)
                HStack(spacing: 14) {
                    SlotTable(editor: editor, pasteMessage: $pasteMessage).frame(minWidth: 280, maxWidth: 494)
                        .layoutPriority(1)
                    SelectionInspector(editor: editor, pasteMessage: $pasteMessage).frame(minWidth: 200, maxWidth: .infinity)
                }
                .frame(minHeight: 260)
                .padding(.horizontal, 16).padding(.top, 14)
                footer(editor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onChange(of: editor) { pasteMessage = nil }
        }
    }

    private func previewAlert(_ failure: OperationFailure) -> some View {
        let name = model.selectedDevice.map { model.profile(of: $0.id).name } ?? ""
        let message = FailureMessage(failure, device: name)
        return HStack {
            AlertBox {
                Text(message.title).fontWeight(.semibold).foregroundStyle(Theme.danger) + Text(verbatim: " " + message.advice)
            }
            IconButton(label: "Dismiss", symbol: "xmark") { model.dismissResult(of: .preview) }
        }
        .padding([.horizontal, .top], 14)
    }

    private func footer(_ editor: SlotEditor) -> some View {
        HStack(spacing: 6) {
            if let pasteMessage {
                Text(pasteMessage).foregroundStyle(Theme.danger)
            } else if editor.refusal != nil {
                Text("Entry refused: the previous value is kept.").foregroundStyle(Theme.danger)
            } else if let slot = model.previewSlot {
                Text("Preview: \(Hours.text(slot))")
            } else if model.hiddenChannels.isEmpty {
                Text("Saved automatically · ⌘Z to undo")
            } else {
                let names = model.hiddenChannels.sorted().map(Channel.spokenName).formatted(.list(type: .and))
                Text("\(names) hidden in the curves: the values can still be edited and will be sent.")
            }
            Spacer()
            Text("Arrows, Tab, Return · ⇧-click to extend").lineLimit(1)
        }
        .font(.system(size: 11)).foregroundStyle(Theme.secondary)
        .padding(.horizontal, 16).frame(height: 30)
    }
}

struct SelectionInspector: View {
    @Environment(AppModel.self) private var model
    let editor: SlotEditor
    @Binding var pasteMessage: String?

    private var rows: ClosedRange<Int> { editor.selectedRows }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(showsHint: true)
            content(showsHint: false)
            ScrollView { content(showsHint: false) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border) }
    }

    private func content(showsHint: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Selection").fontWeight(.semibold)
                Text(editor.selectionLabel).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            VStack(spacing: 3) { ForEach(Channel.all, id: \.self) { channel($0) } }
            if let refusal = editor.refusal {
                AlertBox {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(refusal) is not accepted").fontWeight(.semibold).foregroundStyle(Theme.danger)
                        Text("A channel goes from 0 to 100 %. Correct the value, or Esc to keep \(editor.slots[editor.row].levels[editor.column]).")
                    }
                }
            }
            Spacer(minLength: 0)
            Button { model.edit { $0.ramp() } } label: {
                ViewThatFits(in: .horizontal) {
                    Label(rampTitle, systemImage: "line.diagonal")
                    Label("Ramp", systemImage: "line.diagonal")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PlainButton(height: 30))
            .disabled(!editor.canRamp || model.isEditingLocked)
            if showsHint {
                Text(rows.count > 1
                    ? "Fills the rows in between evenly, channel by channel, from the first row to the last."
                    : "Select at least 2 rows (⇧-click) to make a ramp.")
                    .font(.system(size: 11)).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Button { SlotClipboard.copy(editor) } label: {
                    Label("Copy", systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                }
                Button { pasteMessage = SlotClipboard.paste(into: model) } label: {
                    Label("Paste", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity)
                }
                .disabled(model.isEditingLocked)
            }
            .buttonStyle(PlainButton(height: 26))
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private var rampTitle: LocalizedStringKey {
        rows.count > 1 ? "Ramp \(Hours.text(rows.lowerBound)) → \(Hours.text(rows.upperBound))" : "Ramp"
    }

    private func channel(_ index: Int) -> some View {
        let isHidden = model.hiddenChannels.contains(index)
        let first = editor.slots[rows.lowerBound].levels[index], last = editor.slots[rows.upperBound].levels[index]
        return HStack(spacing: 8) {
            ChannelKey(index: index, color: Channel.color(index), background: Theme.window)
            Text(Channel.name(index))
            if isHidden { Text("hidden").foregroundStyle(Theme.secondary) }
            Spacer(minLength: 0)
            Text(verbatim: rows.count > 1 ? "\(first) → \(last) %" : "\(first) %").fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(size: 12)).lineLimit(1)
        .foregroundStyle(isHidden ? Theme.secondary : Theme.text)
        .frame(height: 20)
        .accessibilityElement(children: .combine)
    }
}

extension SlotEditor {
    var selectionLabel: String {
        let rows = selectedRows
        return rows.count > 1
            ? String(localized: "\(rows.count) slots · \(Hours.text(rows.lowerBound)) → \(Hours.text(rows.upperBound))")
            : String(localized: "1 slot · \(Hours.text(rows.lowerBound))")
    }
}

@MainActor enum SlotClipboard {
    static func copy(_ editor: SlotEditor) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(editor.copiedText, forType: .string)
    }

    /// Returns what went wrong.
    static func paste(into model: AppModel) -> String? {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        do {
            try model.edit { editor in try editor.paste(text) }
            return nil
        } catch PasteError.tooManyRows {
            return String(localized: "Nothing pasted: there are more rows than slots left in the day.")
        } catch {
            return String(localized: "Nothing pasted: 5 values from 0 to 100 are needed on each line.")
        }
    }
}
