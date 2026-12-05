import LightSlotsCore
import SwiftUI
import TC421Kit
import UniformTypeIdentifiers

extension UTType {
    static let lightSlots = UTType(exportedAs: "org.lightslots.program", conformingTo: .json)
}

struct ProgramsScreen: View {
    @Environment(AppModel.self) private var model
    @Binding var isUploading: Bool

    var body: some View {
        ProgramList()
        if model.editor != nil {
            ProgramEditor(isUploading: $isUploading).id(model.selectedProgramID)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "sun.horizon").font(.system(size: 28)).foregroundStyle(Theme.secondary)
                Text("No program yet").font(.system(size: 17, weight: .semibold))
                Text("A program is a day of light, in 48 half-hour slots.").foregroundStyle(Theme.secondary)
                Button("New Program") { model.addProgram(named: String(localized: "Program")) }
                    .buttonStyle(PlainButton(kind: .prominent)).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct ProgramList: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Program?
    @State private var deleting: Program?
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var exported: ExportedPrograms?
    @State private var importMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Programs").font(.system(size: 15, weight: .semibold))
                Text("\(model.library.programs.count) of \(Limits.maxPrograms)")
                    .font(.system(size: 11)).foregroundStyle(Theme.secondary)
                Spacer()
                IconButton(label: "Add a program", symbol: "plus") {
                    model.addProgram(named: String(localized: "Program"))
                }
                .disabled(!model.canAddProgram)
                .help(model.library.programs.count >= Limits.maxPrograms ? Text("20 programs at most.") : Text("Add a program"))
            }
            .padding(.leading, 16).padding(.trailing, 10)
            .frame(height: 52)
            .overlay(alignment: .bottom) { Theme.border.frame(height: 1) }
            ScrollView {
                LazyVStack(spacing: 4) { ForEach(model.library.programs) { row($0) } }.padding(8)
            }
            HStack(spacing: 12) {
                Button("Import…") { isImporting = true }.disabled(!model.canAddProgram)
                Button("Export…") {
                    exported = ExportedPrograms(programs: model.library.programs)
                    isExporting = true
                }
                .disabled(model.library.programs.isEmpty)
                Spacer()
            }
            .buttonStyle(.plain).font(.system(size: 12))
            .padding(.horizontal, 16).frame(height: 36)
            .overlay(alignment: .top) { Theme.border.frame(height: 1) }
        }
        .frame(width: 230)
        .background(Theme.list)
        .overlay(alignment: .trailing) { Theme.border.frame(width: 1) }
        .sheet(item: $editing) { ProgramSheet(program: $0) }
        .confirmationDialog(
            "Delete \(deleting?.name.description ?? "")?", isPresented: deletingBinding, presenting: deleting
        ) { program in
            Button("Delete", role: .destructive) { model.delete(program.id) }
        } message: { _ in
            Text("This cannot be undone. The device is not changed.")
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.lightSlots, .json]) { importFile($0) }
        .fileExporter(
            isPresented: $isExporting, document: exported, contentType: .lightSlots,
            defaultFilename: String(localized: "Programs")
        ) { if case .failure(let error) = $0 { importMessage = error.localizedDescription } }
        .alert("Import", isPresented: messageBinding, presenting: importMessage) { _ in
            Button("OK") {}
        } message: { Text($0) }
    }

    private var deletingBinding: Binding<Bool> { Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }) }
    private var messageBinding: Binding<Bool> {
        Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })
    }

    private func row(_ program: Program) -> some View {
        let isSelected = program.id == model.selectedProgramID
        return Button { model.select(program: program.id) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: IconChoice.programs[program.icon].symbol).font(.system(size: 12))
                        .frame(width: 24, height: 24)
                        .background(Theme.control, in: RoundedRectangle(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.border) }
                    Text(program.name.description).fontWeight(.semibold).lineLimit(1)
                }
                Thumbnail(program: program, isSelected: isSelected).frame(height: 30)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if isSelected { SelectionBackground() } }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isEditingLocked)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            Button("Name and Icon…") { editing = program }
            Button("Duplicate") { model.duplicate(program.id) }.disabled(!model.canAddProgram)
            Button("Export…") {
                exported = ExportedPrograms(programs: [program])
                isExporting = true
            }
            Divider()
            Button("Move Up") { model.move(program: program.id, by: -1) }
                .disabled(program.id == model.library.programs.first?.id)
            Button("Move Down") { model.move(program: program.id, by: 1) }
                .disabled(program.id == model.library.programs.last?.id)
            Divider()
            Button("Delete…", role: .destructive) { deleting = program }
        }
    }

    private func importFile(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            try model.importPrograms(Data(contentsOf: url))
        } catch ImportError.tooMany(let free) {
            importMessage = String(localized: "This file holds too many programs: \(free) can still be added. Nothing was imported.")
        } catch ProgramFileError.unsupportedVersion {
            importMessage = String(localized: "This file comes from a newer version of LightSlots. Nothing was imported.")
        } catch is ProgramFileError {
            importMessage = String(localized: "This is not a valid LightSlots file. Nothing was imported.")
        } catch {
            importMessage = error.localizedDescription
        }
    }
}

struct ExportedPrograms: FileDocument {
    static let readableContentTypes = [UTType.lightSlots]
    let programs: [Program]

    init(programs: [Program]) { self.programs = programs }
    init(configuration: ReadConfiguration) throws {
        programs = try ProgramFile.decode(configuration.file.regularFileContents ?? Data())
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try ProgramFile.encode(programs))
    }
}

/// The brightest channel over the day.
private struct Thumbnail: View {
    let program: Program
    let isSelected: Bool

    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            for (index, slot) in program.slots.enumerated() {
                let level = CGFloat(slot.levels.max() ?? 0) / 100
                path.addLine(to: CGPoint(
                    x: size.width * CGFloat(index) / 47, y: size.height - 2 - (size.height - 4) * level))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            context.fill(path, with: .color(isSelected ? .accentColor.opacity(0.25) : Theme.text.opacity(0.08)))
            context.stroke(path, with: .color(isSelected ? .accentColor : Theme.secondary), lineWidth: 1.2)
        }
        .background(Theme.zebra).clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
    }
}

struct ProgramSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let program: Program
    @State private var name = ""
    @State private var icon = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Name and Icon").font(.system(size: 15, weight: .semibold))
            ByteLimitedField(
                label: "Program name", text: $name, limit: Limits.controllerNameBytes, asciiOnly: true,
                note: name.count > Limits.controllerVisibleCharacters ? "the device shows the first 7" : nil,
                height: 32, onSubmit: save)
            IconPicker(icons: IconChoice.programs, selected: icon) { icon = $0 }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PlainButton()).keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(PlainButton(kind: .prominent))
                    .disabled(!Self.canSave(name))
            }
        }
        .padding(20).frame(width: 280).background(Theme.card).foregroundStyle(Theme.text).font(.system(size: 13))
        .onAppear {
            name = program.name.description
            icon = program.icon
        }
    }

    private static func canSave(_ name: String) -> Bool {
        (try? ProgramName(name))?.isAcceptedByController == true
    }

    private func save() {
        guard Self.canSave(name) else { return }
        model.rename(program: program.id, to: name)
        model.setIcon(icon, ofProgram: program.id)
        dismiss()
    }
}
