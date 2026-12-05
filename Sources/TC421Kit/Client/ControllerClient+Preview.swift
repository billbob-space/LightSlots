extension ControllerClient {
    /// Plays a program. Both opening frames go out before the first levels, frames
    /// are sent one after the other, and cancelling stops between two frames.
    /// A closing frame that fails is reported, even after a cancellation.
    public func preview(
        _ program: Program,
        on controller: Controller,
        progress: @Sendable (Int) -> Void = { _ in }
    ) async throws {
        try await exclusively {
            do {
                try await play(program, on: controller, progress: progress)
            } catch let cancellation as CancellationError {
                try await endPreview(on: controller)
                throw cancellation
            } catch {
                try? await endPreview(on: controller)
                throw error
            }
            try await endPreview(on: controller)
        }
    }

    private func play(
        _ program: Program, on controller: Controller, progress: @Sendable (Int) -> Void
    ) async throws {
        try await send(.beginPreview(name: program.name), to: controller)
        try await Task.sleep(for: timing.repeatInterval)
        try await send(.beginPreview(name: program.name), to: controller)
        var current = -1
        for frame in PreviewPlanner.frames(for: program.slots) {
            if frame.slotIndex != current {
                current = frame.slotIndex
                progress(current)
            }
            let slot = try Slot(frame.levels.map(Int.init))
            try await send(.previewLevels(slot), to: controller)
            try await Task.sleep(for: frame.hold == .long ? timing.previewHold : timing.previewStep)
        }
    }

    private func send(_ command: Command, to controller: Controller) async throws {
        do {
            try await post(command, to: controller)
        } catch {
            throw ClientError.unreachable(.preview, error)
        }
    }

    /// Runs outside the cancelled task, otherwise the device would stay in preview.
    private func endPreview(on controller: Controller) async throws {
        try await Task { try await self.request(.endProgram, on: controller, step: .endPreview) }.value
    }
}
