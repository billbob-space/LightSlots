/// Where an operation stopped. Programs and slots are numbered from 0.
public enum Step: Hashable, Sendable {
    case timeSync
    case clearPrograms
    case beginProgram(Int)
    case slot(program: Int, index: Int)
    case endProgram(Int)
    case endAll
    case wifiSSID
    case wifiPassword
    case wifiOpenSSID
    case preview
    case endPreview
}

public enum ClientError: Error, Equatable, Sendable {
    case busy
    case noPrograms
    case tooManyPrograms(Int)
    /// The program at this position has a name the controller would refuse.
    case nameNotAccepted(program: Int)
    /// The controller answered with a refusal.
    case refused(Step)
    case noAcknowledgement(Step)
    case unreachable(Step, TransportError)
    case broadcastFailed(TransportError)
}
