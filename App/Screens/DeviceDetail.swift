import LightSlotsCore
import SwiftUI
import TC421Kit

struct DeviceDetail: View {
    @Environment(AppModel.self) private var model
    let device: Controller
    @Binding var isUploading: Bool
    @State private var name = ""
    @State private var isPickingIcon = false
    @State private var isJoining = false
    @State private var isErasing = false
    @FocusState private var isNaming: Bool

    private var profile: DeviceProfile { model.profile(of: device.id) }
    private var isLocked: Bool { model.isBusy || model.isUnreachable }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if model.isUnreachable { unreachable }
                identity
                Text("The name and icon are stored on this Mac only; the device knows nothing about them.")
                    .font(.system(size: 11)).foregroundStyle(Theme.secondary).padding(.top, -8)
                group("Clock") { clock }
                group("Live control") { live }
                group("Programs") {
                    upload
                    Theme.border.frame(height: 1)
                    erase
                }
                VStack(alignment: .leading, spacing: 6) {
                    group("Network") { wifi }
                    Text("One operation at a time: the other actions wait for the current one to end.")
                        .font(.system(size: 11)).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .onAppear { name = profile.name }
        .onDisappear {
            if name != profile.name { model.rename(device.id, to: name) }
            model.stopLive()
        }
        .task(id: model.results[.clock]) {
            guard case .success = model.results[.clock] else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { model.dismissResult(of: .clock) }
        }
        .sheet(isPresented: $isJoining) { WiFiSheet(deviceName: profile.name) }
        .sheet(isPresented: $isErasing) { EraseSheet(deviceName: profile.name) }
    }

    private var unreachable: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash").font(.system(size: 16)).foregroundStyle(Theme.danger)
            (Text("\(profile.name) cannot be reached at \(device.host).").fontWeight(.semibold).foregroundStyle(Theme.danger)
                + Text(verbatim: " ")
                + Text("It may be off, or on another address or network. Search again to find it."))
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
            SearchButton(height: 26)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Theme.dangerBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.danger) }
    }

    private var identity: some View {
        HStack(alignment: .top, spacing: 16) {
            Button { isPickingIcon = true } label: {
                Image(systemName: IconChoice.devices[safe: profile.icon].symbol).font(.system(size: 26, weight: .light))
                    .frame(width: 60, height: 60)
                    .background(Theme.control, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(isPickingIcon ? Color.accentColor : Theme.border)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Change the device icon"))
            .popover(isPresented: $isPickingIcon, arrowEdge: .bottom) {
                IconPicker(icons: IconChoice.devices, selected: profile.icon) {
                    model.setIcon($0, of: device.id)
                    isPickingIcon = false
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Device name").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                ByteLimitedField(
                    label: "Device name", text: $name, limit: Limits.nameBytes,
                    font: .system(size: 15, weight: .semibold), height: 32, width: 280, onSubmit: saveName)
                    .focused($isNaming)
                    .onChange(of: isNaming) { if !isNaming { saveName() } }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 4) {
                Text("Identifier").foregroundStyle(Theme.secondary)
                Text(device.id.description).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                Text("IP address").foregroundStyle(Theme.secondary).padding(.top, 4)
                Text(device.host).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
            }
            .font(.system(size: 12))
            .frame(minWidth: 130, alignment: .leading)
            .padding(.top, 4)
        }
    }

    private func saveName() {
        model.rename(device.id, to: name)
        name = profile.name
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.secondary).padding(.horizontal, 4)
            VStack(spacing: 0) { content() }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border) }
        }
    }

    private func row(
        _ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey, _ operation: LightSlotsCore.Operation,
        @ViewBuilder trailing: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Theme.secondary).frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(.medium)
                    Text(text).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                trailing()
            }
            if case .failure(let failure) = model.results[operation], failure != .unreachable {
                let message = FailureMessage(failure, device: profile.name)
                AlertBox {
                    Text(message.title).fontWeight(.semibold).foregroundStyle(Theme.danger)
                        + Text(verbatim: " " + message.advice)
                }
                .padding(.leading, 30)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func busy(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
        }
        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
    }

    private func done(_ text: Text) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").fontWeight(.bold)
            text
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.success)
    }

    private var clock: some View {
        row("clock", "Device time", "Sends the time of this Mac to \(profile.name).", .clock) {
            if model.running == .clock {
                busy("Setting…")
            } else {
                if case .success(let date) = model.results[.clock] {
                    done(Text("Time set: \(date.formatted(date: .omitted, time: .shortened))"))
                }
                if case .success = model.results[.clock] {} else {
                    Button(isFailed(.clock) ? "Try Again" : "Set Time") { Task { await model.syncClock() } }
                        .buttonStyle(PlainButton()).disabled(isLocked)
                }
            }
        }
    }

    private func isFailed(_ operation: LightSlotsCore.Operation) -> Bool {
        if case .failure = model.results[operation] { true } else { false }
    }

    private var live: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("slider.horizontal.3", "Set the lamps by hand", "\(profile.name) follows the sliders, then goes back to its program when you stop.", .live) {
                if model.running == .live {
                    Button("Hand Back") { model.stopLive() }.buttonStyle(PlainButton(kind: .prominent))
                } else {
                    Button("Take Control") { Task { await model.startLive() } }.buttonStyle(PlainButton()).disabled(isLocked)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Channel.all, id: \.self) { index in
                    HStack(spacing: 10) {
                        ChannelKey(index: index, color: Channel.color(index), background: Theme.card, showsLine: false)
                        ChannelLabel(index: index).frame(width: 74, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(model.liveLevels[index]) },
                                set: { model.setLive(channel: index, to: Int($0.rounded())) }),
                            in: 0...100
                        )
                        .tint(Channel.color(index))
                        .accessibilityLabel(Text(Channel.name(index)))
                        Text(verbatim: "\(model.liveLevels[index]) %").monospacedDigit()
                            .frame(width: 46, alignment: .trailing)
                    }
                }
                HStack(spacing: 8) {
                    Button("All Off") { model.setLiveAll(to: 0) }.buttonStyle(PlainButton())
                    Button("All at Maximum") { model.setLiveAll(to: 100) }.buttonStyle(PlainButton())
                }
                .padding(.top, 2)
            }
            .font(.system(size: 12))
            .padding(.leading, 44).padding(.trailing, 14).padding(.bottom, 14)
        }
    }

    private var upload: some View {
        row("paperplane", "Send the programs", "Sends the \(model.library.programs.count) programs of this Mac to the device.", .upload) {
            if case .success = model.results[.upload] { done(Text("Sent")) }
            Button("Send…") { isUploading = true }.buttonStyle(PlainButton())
                .disabled(isLocked || model.library.programs.isEmpty)
        }
    }

    private var erase: some View {
        row("trash", "Erase the programs of the device", "The programs of this Mac are kept.", .clear) {
            if model.running == .clear {
                busy("Erasing…")
            } else {
                if case .success = model.results[.clear] { done(Text("Erased")) }
                Button("Erase…") { isErasing = true }.buttonStyle(PlainButton(kind: .danger)).disabled(isLocked)
            }
        }
    }

    private var wifi: some View {
        row("wifi", "Join a Wi-Fi network", "Makes \(profile.name) join another Wi-Fi network.", .wifi) {
            if model.running == .wifi {
                busy("Joining…")
            } else {
                if case .success = model.results[.wifi] { done(Text("Settings received")) }
                Button("Join…") { isJoining = true }.buttonStyle(PlainButton()).disabled(isLocked)
            }
        }
    }
}

struct EraseSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let deviceName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "trash").font(.system(size: 24)).foregroundStyle(Theme.danger)
            Text("Erase the programs of \(deviceName)?").font(.system(size: 14, weight: .semibold))
            Text("Every program stored on the device will be deleted. The \(model.library.programs.count) programs of this Mac are kept: you can send them again.")
                .font(.system(size: 12)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PlainButton()).keyboardShortcut(.cancelAction)
                Button("Erase") {
                    dismiss()
                    Task { await model.clearDevice() }
                }
                .buttonStyle(PlainButton(kind: .dangerProminent))
            }
            .padding(.top, 6)
        }
        .padding(20).frame(width: 380).background(Theme.card).foregroundStyle(Theme.text).font(.system(size: 13))
    }
}
