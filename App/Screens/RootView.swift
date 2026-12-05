import LightSlotsCore
import SwiftUI
import TC421Kit

enum Section { case devices, programs }

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State var section = Section.devices
    @State private var isUploading = false
    @State private var activity: (any NSObjectProtocol)?
    /// Off in the gallery.
    var searchesOnAppear = true

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(section: $section)
            switch section {
            case .devices: DevicesScreen(isUploading: $isUploading, section: $section)
            case .programs: ProgramsScreen(isUploading: $isUploading)
            }
        }
        .background(Theme.window)
        .foregroundStyle(Theme.text)
        .font(.system(size: 13))
        .frame(minWidth: 960, minHeight: 640)
        .ignoresSafeArea()
        .sheet(isPresented: $isUploading) { UploadSheet() }
        .task { if searchesOnAppear, model.search == .idle { await model.search() } }
        .onChange(of: model.running) { keepAwake(model.running == .upload || model.running == .preview) }
        .alert("Your programs could not be read", isPresented: .constant(model.setAsideLibrary != nil && !seenNotice)) {
            Button("OK") { seenNotice = true }
        } message: {
            Text("The file was set aside and LightSlots starts empty. It is kept here: \(model.setAsideLibrary?.lastPathComponent ?? "")")
        }
    }

    @State private var seenNotice = false

    private func keepAwake(_ isOn: Bool) {
        if isOn, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .userInitiated], reason: "Talking to a controller")
        } else if !isOn, let current = activity {
            ProcessInfo.processInfo.endActivity(current)
            activity = nil
        }
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var section: Section

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "LightSlots").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                .padding(.horizontal, 8).padding(.bottom, 4)
            item("Devices", "wifi.router", .devices, count: model.devices.isEmpty ? nil : model.devices.count)
            item("Programs", "sun.horizon", .programs, count: model.library.programs.count)
            Spacer()
            if section == .programs, let device = model.selectedDevice { target(device) }
        }
        .padding(.top, 50).padding([.horizontal, .bottom], 10)
        .frame(width: 200)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
        .overlay(alignment: .trailing) { Theme.border.frame(width: 1) }
    }

    private func item(_ title: LocalizedStringKey, _ symbol: String, _ value: Section, count: Int?) -> some View {
        Button { section = value } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(Color.accentColor).frame(width: 16)
                Text(title).fontWeight(section == value ? .semibold : .regular)
                Spacer()
                if let count { Text(count, format: .number).font(.system(size: 11)).foregroundStyle(Theme.secondary) }
            }
            .padding(.horizontal, 8).frame(height: 28)
            .background { if section == value { SelectionBackground() } }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(section == value ? .isSelected : [])
    }

    private func target(_ device: Controller) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Target device").font(.system(size: 11)).foregroundStyle(Theme.secondary)
            Text(model.profile(of: device.id).name).fontWeight(.semibold)
            Text(device.host).font(Theme.mono).foregroundStyle(Theme.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border) }
    }
}

/// Preview and Send, shared by both screens.
struct OperationButtons: View {
    @Environment(AppModel.self) private var model
    @Binding var isUploading: Bool
    var beforePreview: () -> Void = {}

    var body: some View {
        if model.running == .preview {
            Button { model.stopPreview() } label: {
                Label(model.isStoppingPreview ? "Stopping…" : "Stop", systemImage: "stop.fill")
            }
            .buttonStyle(PlainButton(kind: .prominent))
            .disabled(model.isStoppingPreview)
        } else {
            Button {
                beforePreview()
                Task { await model.preview() }
            } label: { Label("Preview", systemImage: "play") }
                .buttonStyle(PlainButton())
                .disabled(model.isBusy || model.selectedDevice == nil || model.selectedProgram == nil)
        }
        Button { isUploading = true } label: { Label("Send…", systemImage: "paperplane") }
            .buttonStyle(PlainButton(kind: .prominent))
            .disabled(model.isBusy || model.selectedDevice == nil || model.library.programs.isEmpty)
    }
}
