import Foundation

struct ActivityObservation: Sendable {
    var processKey: String
    var providerIdentity: String?
    var source: SessionSource = .local
    var generation: UInt64
    var observedAt: Date
    var providerActivity: ProviderActivity?
    var inferredActive: Bool
    var disconnected = false
}

struct StatusUpdate: Equatable, Sendable {
    var status: SessionStatus
    var shouldChime = false
    var lastActivityAt: Date?
}

/// Pure, source-freshness-aware state machine. Calling code coalesces shouldChime per refresh.
struct SessionStatusReducer {
    private struct State {
        var identity: String?
        var generation: UInt64
        var status: SessionStatus
        var working: Bool
        var review = false
        var pending: Bool?
        var pendingCount = 0
        var completion: String?
        var lastWasCompleted = false
        var lastActivityAt: Date?
        var disconnected = false
    }
    private var states: [String: State] = [:]

    mutating func observe(_ input: ActivityObservation) -> StatusUpdate {
        var old = states[input.processKey]
        if old?.identity != input.providerIdentity { old = nil }
        if input.disconnected {
            if var state = old { state.disconnected = true; state.status = .disconnected; states[input.processKey] = state }
            return StatusUpdate(status: .disconnected, lastActivityAt: old?.lastActivityAt)
        }
        if let state = old, input.generation <= state.generation {
            return StatusUpdate(status: state.status, lastActivityAt: state.lastActivityAt)
        }
        if old?.disconnected == true { old = nil } // Reconnection is a fresh baseline, not a completion.
        guard var state = old else {
            let status: SessionStatus
            switch input.providerActivity {
            case .inProgress: status = .inProgress
            case .needsInput: status = .needsInput
            case .ready, .completed: status = .ready
            case nil: status = input.inferredActive ? .inProgress : .ready
            }
            let completion: String?
            if case .completed(let token) = input.providerActivity { completion = token } else { completion = nil }
            let completed: Bool
            if case .completed = input.providerActivity { completed = true } else { completed = false }
            let state = State(identity: input.providerIdentity, generation: input.generation, status: status, working: status == .inProgress, completion: completion, lastWasCompleted: completed, lastActivityAt: status == .inProgress ? input.observedAt : nil)
            states[input.processKey] = state
            return StatusUpdate(status: status, lastActivityAt: state.lastActivityAt)
        }
        state.generation = input.generation
        var chime = false
        if let provider = input.providerActivity {
            state.pending = nil; state.pendingCount = 0
            switch provider {
            case .inProgress:
                state.working = true; state.review = false; state.status = .inProgress; state.lastActivityAt = input.observedAt
                state.lastWasCompleted = false
            case .needsInput:
                state.status = .needsInput; state.lastWasCompleted = false
            case .ready:
                if state.working { state.review = true }
                state.working = false
                state.status = state.review ? .reviewRequested : .ready
                state.lastWasCompleted = false
            case .completed(let token):
                let newCompletion = token.map { $0 != state.completion } ?? (!state.lastWasCompleted && state.working)
                if state.working || newCompletion { state.review = true; chime = true; state.lastActivityAt = input.observedAt }
                state.working = false
                state.status = state.review ? .reviewRequested : .ready
                state.completion = token ?? state.completion
                state.lastWasCompleted = true
            }
        } else {
            if state.pending == input.inferredActive { state.pendingCount += 1 }
            else { state.pending = input.inferredActive; state.pendingCount = 1 }
            if state.pendingCount >= 2 {
                if input.inferredActive {
                    state.working = true; state.review = false; state.status = .inProgress; state.lastActivityAt = input.observedAt
                } else {
                    if state.working { state.review = true }
                    state.working = false
                    state.status = state.review ? .reviewRequested : .ready
                }
            }
        }
        states[input.processKey] = state
        return StatusUpdate(status: state.status, shouldChime: chime, lastActivityAt: state.lastActivityAt)
    }

    mutating func acknowledge(processKey: String) {
        guard var state = states[processKey] else { return }
        state.review = false
        if state.status == .reviewRequested { state.status = .ready }
        states[processKey] = state
    }
    mutating func remove(processKey: String) { states.removeValue(forKey: processKey) }
    mutating func retain(processKeys: Set<String>, source: SessionSource) {
        states = states.filter { !$0.key.hasPrefix(source.key + ":") || processKeys.contains($0.key) }
    }
}

enum CacheEstimate: Equatable {
    case unknown, warm(TimeInterval), cold
    init(lastActivityAt: Date?, now: Date) {
        guard let lastActivityAt else { self = .unknown; return }
        let remaining = 300 - max(0, now.timeIntervalSince(lastActivityAt))
        self = remaining > 0 ? .warm(remaining) : .cold
    }
    var label: String {
        switch self {
        case .unknown: return "Cache unknown"
        case .cold: return "Cache cold"
        case .warm(let remaining):
            let seconds = Int(ceil(remaining))
            return String(format: "Cache ~%d:%02d", seconds / 60, seconds % 60)
        }
    }
}
