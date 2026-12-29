import Foundation

struct PendingBreakpoint: Identifiable {
    enum Phase: String {
        case request = "REQUEST"
        case response = "RESPONSE"
    }

    let id: UUID = UUID()
    let phase: Phase
    var flow: CapturedFlow
    let createdAt: Date = Date()
    private let continuation: CheckedContinuation<BreakpointAction, Never>

    init(phase: Phase, flow: CapturedFlow, continuation: CheckedContinuation<BreakpointAction, Never>) {
        self.phase = phase
        self.flow = flow
        self.continuation = continuation
    }

    func resolve(with action: BreakpointAction) {
        continuation.resume(returning: action)
    }
}

enum BreakpointAction {
    case resume(CapturedFlow)
    case drop
}

/// Manages paused HTTP requests/responses awaiting user inspection and editing.
@MainActor
final class BreakpointCoordinator: ObservableObject {
    static let shared = BreakpointCoordinator()

    @Published private(set) var queue: [PendingBreakpoint] = []

    var activeBreakpoint: PendingBreakpoint? { queue.first }

    func pause(phase: PendingBreakpoint.Phase, flow: CapturedFlow) async -> BreakpointAction {
        await withCheckedContinuation { continuation in
            let item = PendingBreakpoint(phase: phase, flow: flow, continuation: continuation)
            self.queue.append(item)
        }
    }

    func continueBreakpoint(id: UUID, updatedFlow: CapturedFlow) {
        guard let idx = queue.firstIndex(where: { $0.id == id }) else { return }
        let item = queue.remove(at: idx)
        item.resolve(with: .resume(updatedFlow))
    }

    func dropBreakpoint(id: UUID) {
        guard let idx = queue.firstIndex(where: { $0.id == id }) else { return }
        let item = queue.remove(at: idx)
        item.resolve(with: .drop)
    }

    func continueAll() {
        let items = queue
        queue.removeAll()
        for item in items {
            item.resolve(with: .resume(item.flow))
        }
    }
}
