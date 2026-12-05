public struct UploadProgress: Hashable, Sendable {
    public let program: Int
    public let programCount: Int
    public let name: ProgramName
    public let slotsDone: Int
}

/// The exact order of the upload frames.
public enum UploadSequence {
    public static func validate(_ programs: [Program]) throws(ClientError) {
        guard !programs.isEmpty else { throw .noPrograms }
        guard programs.count <= Limits.maxPrograms else { throw .tooManyPrograms(programs.count) }
        if let refused = programs.firstIndex(where: { !$0.name.isAcceptedByController }) {
            throw .nameNotAccepted(program: refused)
        }
    }

    public static func steps(for programs: [Program]) -> [(step: Step, command: Command)] {
        var steps: [(step: Step, command: Command)] = []
        for (position, program) in programs.enumerated() {
            steps.append((.beginProgram(position), .beginProgram(index: position, name: program.name)))
            for (index, slot) in program.slots.enumerated() {
                steps.append((.slot(program: position, index: index), .slot(index: index, slot)))
            }
            steps.append((.endProgram(position), .endProgram))
        }
        steps.append((.endAll, .endAll))
        return steps
    }
}

extension ControllerClient {
    /// Stops at the first missing acknowledgement.
    public func upload(
        _ programs: [Program],
        to controller: Controller,
        progress: @Sendable (UploadProgress) -> Void = { _ in }
    ) async throws {
        try UploadSequence.validate(programs)
        try await exclusively {
            try await waitAfterLastSession(on: controller)
            for (step, command) in UploadSequence.steps(for: programs) {
                if case .endAll = step { markSessionEnd(on: controller) }
                defer { if case .endAll = step { markSessionEnd(on: controller) } }
                try await request(command, on: controller, step: step)
                if case .beginProgram = step { try await Task.sleep(for: timing.programPause) }
                guard case .slot(let program, let index) = step else { continue }
                progress(UploadProgress(
                    program: program, programCount: programs.count,
                    name: programs[program].name, slotsDone: index + 1))
                try await Task.sleep(for: timing.slotPause)
            }
        }
    }
}
