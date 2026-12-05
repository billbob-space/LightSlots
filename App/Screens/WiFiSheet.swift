import LightSlotsCore
import SwiftUI
import TC421Kit

struct WiFiSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let deviceName: String
    @State var isOpen = false
    @State private var ssid = ""
    @State private var password = ""
    @State private var security = WiFiSecurity.wpaPSK
    @State private var cipher = WiFiCipher.aes
    @State private var remembers = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect \(deviceName) to Wi-Fi").font(.system(size: 15, weight: .semibold))
                Text("\(deviceName) will join this network and leave the current one.")
                    .font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
            row("Network type") {
                choice("Network type", $isOpen, [(false, "Protected network"), (true, "Open network")])
            }
            row("Network name") {
                ByteLimitedField(label: "Network name", text: $ssid, limit: Limits.wifiBytes, note: "spaces count")
            }
            if !isOpen {
                row("Password") {
                    ByteLimitedField(
                        label: "Password", text: $password, limit: Limits.wifiBytes, isSecure: true, note: "spaces count")
                }
                row("Security") {
                    choice("Security", $security, [(.wpaPSK, "WPA"), (.wpa2PSK, "WPA2")])
                }
                row("Encryption") {
                    choice("Encryption", $cipher, [(.aes, "AES"), (.tkip, "TKIP")])
                }
                row("") { Toggle("Remember the password on this Mac", isOn: $remembers) }
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                Text("If the name or password is wrong, \(deviceName) will not be able to join the network and cannot be reached from this Mac any more.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.muted, in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(PlainButton()).keyboardShortcut(.cancelAction)
                Button("Connect") {
                    guard let configuration else { return }
                    dismiss()
                    Task { await model.join(configuration, remembersPassword: remembers) }
                }
                .buttonStyle(PlainButton(kind: .prominent))
                .disabled(configuration == nil)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(width: 500)
        .background(Theme.card).foregroundStyle(Theme.text).font(.system(size: 13))
        .onAppear(perform: restore)
    }

    private func restore() {
        guard let saved = model.library.wifi else { return }
        ssid = saved.ssid
        isOpen = saved.isOpen
        security = WiFiSecurity(rawValue: saved.security) ?? .wpaPSK
        cipher = WiFiCipher(rawValue: saved.cipher) ?? .aes
        remembers = saved.remembersPassword
        if saved.remembersPassword { password = model.rememberedPassword ?? "" }
    }

    private var configuration: WiFiConfiguration? {
        guard let name = try? WiFiText(ssid) else { return nil }
        if isOpen { return .open(ssid: name) }
        guard let secret = try? WiFiText(password) else { return nil }
        return .protected(ssid: name, password: secret, security: security, cipher: cipher)
    }

    private func row(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).frame(width: 150, alignment: .trailing)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func choice<Value: Hashable>(
        _ label: LocalizedStringKey, _ selection: Binding<Value>, _ options: [(Value, LocalizedStringKey)]
    ) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let isOn = selection.wrappedValue == value
                Button { selection.wrappedValue = value } label: {
                    Text(title).font(.system(size: 12, weight: isOn ? .semibold : .regular))
                        .foregroundStyle(isOn ? Theme.text : Theme.secondary)
                        .padding(.horizontal, 12).frame(height: 24)
                        .background {
                            if isOn {
                                RoundedRectangle(cornerRadius: 5).fill(Theme.card)
                                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Theme.muted, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(label))
    }
}
