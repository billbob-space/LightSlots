import LightSlotsCore
import SwiftUI
import TC421Kit

extension Step {
    var place: String {
        switch self {
        case .beginProgram(let index): String(localized: "at the start of program \(index + 1)")
        case .slot(let program, let index):
            String(localized: "at \(Hours.text(index)) (slot \(index + 1) of 48) in program \(program + 1)")
        case .endProgram(let index): String(localized: "at the end of program \(index + 1)")
        case .endAll: String(localized: "at the final frame")
        default: ""
        }
    }
}

enum Hours {
    static func text(_ slot: Int) -> String {
        let minutes = slot * 30
        return "\(minutes / 60 < 10 ? "0" : "")\(minutes / 60):\(minutes % 60 == 0 ? "00" : "30")"
    }
}

/// What happened, then what to do.
struct FailureMessage {
    let title: String
    let advice: String

    init(_ failure: OperationFailure, device: String) {
        switch failure {
        case .noAnswer:
            title = String(localized: "\(device) did not answer after 3 attempts.")
            advice = String(localized: "Check that it is on and on the same network as this Mac, then try again.")
        case .unreachable:
            title = String(localized: "\(device) cannot be reached.")
            advice = String(localized: "It may be off, or on another address or network. Search again to find it.")
        case .portInUse:
            title = String(localized: "The network port is already in use.")
            advice = String(localized: "Quit the other application that uses it, then try again.")
        case .previewNotClosed:
            title = String(localized: "\(device) did not confirm the end of the preview.")
            advice = String(localized: "It may still be playing it: start a preview again and stop it, or restart the device.")
        case .nameNotAccepted(let program):
            title = String(localized: "The name of program \(program + 1) cannot be sent.")
            advice = String(localized: "The device accepts up to 9 characters, without accents or emoji. Rename the program, then send again.")
        case .refused(let step):
            title = String(localized: "\(device) refused the name \(step.place).")
            advice = String(localized: "The upload is incomplete. Use at most 9 characters, without accents or emoji, then send again from the start.")
        case .other(let detail):
            title = String(localized: "The operation failed.")
            advice = detail
        }
    }
}
