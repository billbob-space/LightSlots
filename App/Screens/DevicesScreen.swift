import LightSlotsCore
import SwiftUI
import TC421Kit

struct DevicesScreen: View {
    @Environment(AppModel.self) private var model
    @Binding var isUploading: Bool
    @Binding var section: Section

    var body: some View {
        list
        VStack(spacing: 0) {
            PaneHeader(title: title, subtitle: subtitle) {
                if model.devices.count > 1 { picker }
                OperationButtons(isUploading: $isUploading) { section = .programs }
            }
            if let device = model.selectedDevice {
                DeviceDetail(device: device, isUploading: $isUploading).id(device.id)
            } else {
                EmptySearch()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var title: Text {
        guard let device = model.selectedDevice else { return Text("Devices") }
        return Text(model.profile(of: device.id).name)
    }

    private var subtitle: Text {
        if model.search == .searching { return Text("Searching") }
        return model.devices.isEmpty ? Text("No device") : Text("\(model.devices.count) devices on the network")
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Devices").font(.system(size: 15, weight: .semibold))
                Spacer()
                SearchButton(height: 26).fixedSize()
            }
            .padding(.leading, 16).padding(.trailing, 10)
            .frame(height: 52)
            .overlay(alignment: .bottom) { Theme.border.frame(height: 1) }
            if model.search == .searching {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Searching the local network…")
                    Spacer()
                }
                .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            ScrollView {
                VStack(spacing: 4) { ForEach(model.devices) { row($0) } }.padding(8)
                if model.devices.isEmpty, let message = listMessage {
                    message.font(.system(size: 12)).foregroundStyle(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
                }
            }
            Text("The list is rebuilt at each launch; names and icons are remembered.")
                .font(.system(size: 11)).foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .overlay(alignment: .top) { Theme.border.frame(height: 1) }
        }
        .frame(width: 230)
        .background(Theme.list)
        .overlay(alignment: .trailing) { Theme.border.frame(width: 1) }
    }

    private var listMessage: Text? {
        switch model.search {
        case .done: Text("No device.")
        case .failed: Text("The search could not be made.")
        case .idle, .searching: nil
        }
    }

    private func row(_ device: Controller) -> some View {
        let profile = model.profile(of: device.id)
        let isSelected = device.id == model.selectedDeviceID
        return Button { model.select(device: device.id) } label: {
            HStack(spacing: 10) {
                Image(systemName: IconChoice.devices[safe: profile.icon].symbol).font(.system(size: 16))
                    .frame(width: 34, height: 34)
                    .background(Theme.control, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name).fontWeight(.semibold)
                    Text(device.id.description).font(Theme.mono).foregroundStyle(Theme.secondary)
                    Text(device.host).font(Theme.mono).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background { if isSelected { SelectionBackground() } }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.running != nil)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var picker: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(model.devices) { device in
                    Button(model.profile(of: device.id).name) { model.select(device: device.id) }
                }
            } label: { title }
                .fixedSize()
                .disabled(model.running != nil)
                .accessibilityLabel(Text("Target device"))
            Theme.border.frame(width: 1, height: 20)
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element { self[indices.contains(index) ? index : 0] }
}

struct SearchButton: View {
    @Environment(AppModel.self) private var model
    var kind = PlainButton.Kind.standard
    var height: CGFloat = 28

    var body: some View {
        Button { Task { await model.search() } } label: { Label("Search", systemImage: "arrow.clockwise") }
            .buttonStyle(PlainButton(kind: kind, height: height))
            .disabled(model.isBusy)
    }
}

private struct EmptySearch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 14).fill(isError ? Theme.dangerBackground : Theme.muted)
                .frame(width: 56, height: 56)
                .overlay {
                    if model.search == .searching {
                        ProgressView()
                    } else {
                        Image(systemName: symbol).font(.system(size: 24))
                            .foregroundStyle(isError ? Theme.danger : Theme.secondary)
                    }
                }
            Text(title).font(.system(size: 17, weight: .semibold))
            Text(text).foregroundStyle(Theme.secondary).lineSpacing(3)
            HStack(spacing: 8) {
                if let settings {
                    Button(settings.label) { openURL(settings.url) }.buttonStyle(PlainButton())
                }
                if model.search != .searching { SearchButton(kind: .prominent) }
            }
            .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 440)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var failure: SearchFailure? {
        if case .failed(let failure) = model.search { failure } else { nil }
    }

    private var isError: Bool { failure != nil }

    private var symbol: String {
        switch failure {
        case .denied: "shield"
        case .portInUse: "powerplug"
        case .noNetwork: "wifi.slash"
        case .other: "exclamationmark.triangle"
        case nil: "wifi.router"
        }
    }

    private var title: LocalizedStringKey {
        switch failure {
        case .denied: "Local network access denied"
        case .portInUse: "Network port already in use"
        case .noNetwork: "This Mac is not connected to any network"
        case .other: "The search could not be made"
        case nil: model.search == .searching || model.search == .idle ? "Searching for controllers…" : "No device found"
        }
    }

    private var text: LocalizedStringKey {
        switch failure {
        case .denied:
            "Without this permission, LightSlots cannot find your controllers. Allow it in System Settings › Privacy & Security › Local Network, then search again."
        case .portInUse:
            "Another application uses the port LightSlots needs to talk to controllers. Quit it, then search again."
        case .noNetwork: "Connect it to the Wi-Fi or wired network of your controller, then search again."
        case .other(let error): "\(String(describing: error))"
        case nil:
            model.search == .searching || model.search == .idle
                ? "LightSlots is asking the local network. This takes one or two seconds."
                : "Check that the controller is on and connected to the same network as this Mac, then search again."
        }
    }

    private var settings: (label: LocalizedStringKey, url: URL)? {
        switch failure {
        case .denied:
            ("Open System Settings…", URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!)
        case .noNetwork:
            ("Open Network Settings…", URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension")!)
        default: nil
        }
    }
}
