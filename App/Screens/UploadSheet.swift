import LightSlotsCore
import SwiftUI
import TC421Kit

/// Not cancellable: what an interrupted upload leaves on the device is not known yet.
struct UploadSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var hasStarted = false

    private var count: Int { model.library.programs.count }
    private var deviceName: String { model.selectedDevice.map { model.profile(of: $0.id).name } ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.running == .upload {
                progress
            } else if hasStarted, case .failure(let failure) = model.results[.upload] {
                failed(failure)
            } else if hasStarted, case .success = model.results[.upload] {
                succeeded
            } else {
                confirmation
            }
        }
        .padding(20).frame(width: 420).background(Theme.card).foregroundStyle(Theme.text).font(.system(size: 13))
        .interactiveDismissDisabled(model.running == .upload)
    }

    private func start() {
        hasStarted = true
        Task { await model.upload() }
    }

    private func title(_ text: Text) -> some View { text.font(.system(size: 15, weight: .semibold)) }

    @ViewBuilder private var confirmation: some View {
        title(Text("Send the programs to \(deviceName)?"))
        Text("The \(count) programs of this Mac will be sent. Those already on the device may be replaced.")
            .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
        let rejected = model.library.programs.filter { !$0.name.isAcceptedByController }.map(\.name.description)
        if !rejected.isEmpty {
            AlertBox {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The device would refuse: \(rejected.formatted(.list(type: .and))).")
                        .fontWeight(.semibold).foregroundStyle(Theme.danger)
                    Text("It accepts up to 9 characters, without accents or emoji. Rename these programs, then send.")
                }
            }
        }
        HStack(spacing: 8) {
            Spacer()
            Button("Cancel") { dismiss() }.buttonStyle(PlainButton()).keyboardShortcut(.cancelAction)
            Button("Send", action: start).buttonStyle(PlainButton(kind: .prominent)).keyboardShortcut(.defaultAction)
                .disabled(!rejected.isEmpty)
        }
    }

    @ViewBuilder private var progress: some View {
        title(Text("Sending to \(deviceName)"))
        let current = model.uploadProgress
        let total = Double(max(count, 1) * Limits.slotCount)
        let sent = Double((current?.program ?? 0) * Limits.slotCount + (current?.slotsDone ?? 0))
        ProgressView(value: min(sent, total), total: total)
        HStack {
            Text("Program \((current?.program ?? 0) + 1) of \(count)")
            if let current { Text(current.name.description).fontWeight(.semibold) }
            Spacer()
            Text("slot \(current?.slotsDone ?? 0) of 48").monospacedDigit()
        }
        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
        Text("Keep the device on until the end.").font(.system(size: 11)).foregroundStyle(Theme.secondary)
    }

    @ViewBuilder private var succeeded: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle").font(.system(size: 20)).foregroundStyle(Theme.success)
            title(Text("Sent"))
        }
        Text("\(deviceName) confirmed every program.").font(.system(size: 12))
        HStack {
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(PlainButton(kind: .prominent)).keyboardShortcut(.defaultAction)
        }
    }

    @ViewBuilder private func failed(_ failure: OperationFailure) -> some View {
        let message = FailureMessage(failure, device: deviceName)
        let nothingSent = if case .nameNotAccepted = failure { true } else { false }
        title(nothingSent ? Text("Nothing was sent") : Text("The programs were not all sent"))
        AlertBox {
            VStack(alignment: .leading, spacing: 2) {
                Text(message.title).fontWeight(.semibold).foregroundStyle(Theme.danger)
                if case .noAnswer(let step) = failure, !step.place.isEmpty { Text("Sending stopped \(step.place).") }
                Text(message.advice)
            }
        }
        if !nothingSent {
            Text("The device may hold only part of the programs. Send everything again from the start.").font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: 8) {
            Spacer()
            Button("Close") { dismiss() }.buttonStyle(PlainButton()).keyboardShortcut(.cancelAction)
            if !nothingSent { Button("Send Again", action: start).buttonStyle(PlainButton(kind: .prominent)) }
        }
    }
}
