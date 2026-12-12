import Foundation

public let orphanAfterSeconds: TimeInterval = 90

public enum RunStatus: Hashable, Sendable {
    case running
    case waitingUser
    case waitingPermission
    case waitingAgents
    case waitingCI
    case waitingTests
    case blocked
    case stalled
    case pausing
    case paused
    /// The PR is ready and the run waits on its reviewers, until it merges or the person ends it.
    case inReview
    case orphaned
    case done
    case failed
    case cancelled
    case unknown(String)

    public static let known: [RunStatus] = [
        .running, .waitingUser, .waitingPermission, .waitingAgents, .waitingCI, .waitingTests, .blocked,
        .stalled, .pausing, .paused, .inReview, .orphaned, .done, .failed, .cancelled,
    ]

    public init(rawValue: String) {
        self = Self.known.first { $0.rawValue == rawValue } ?? .unknown(rawValue)
    }

    public var rawValue: String {
        switch self {
        case .running: return "running"
        case .waitingUser: return "waiting_user"
        case .waitingPermission: return "waiting_permission"
        case .waitingAgents: return "waiting_agents"
        case .waitingCI: return "waiting_ci"
        case .waitingTests: return "waiting_tests"
        case .blocked: return "blocked"
        case .stalled: return "stalled"
        case .pausing: return "pausing"
        case .paused: return "paused"
        case .inReview: return "in_review"
        case .orphaned: return "orphaned"
        case .done: return "done"
        case .failed: return "failed"
        case .cancelled: return "cancelled"
        case .unknown(let raw): return raw
        }
    }

    public var isTerminal: Bool {
        self == .done || self == .failed || self == .cancelled
    }

    public var isWaitingOnPerson: Bool {
        self == .waitingUser || self == .waitingPermission || self == .blocked || self == .stalled || self == .orphaned
    }
}

extension RunStatus: Decodable {
    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }
}

/// A run whose session stopped beating (closed, or its mod went down) is orphaned. It keeps its place on the board, with
/// the runs waiting on the person: only a pause, an end or a discard moves a card down, so a lost session is never
/// hidden. A run in review waits on its reviewers, not on its session, so like a paused one it is never orphaned: closing the
/// session it was opened from does not leave it lost.
public func effectiveStatus(_ run: Run, now: TimeInterval) -> RunStatus {
    if run.status.isTerminal || run.status == .paused || run.status == .inReview { return run.status }
    return now - run.owner.heartbeatAt > orphanAfterSeconds ? .orphaned : run.status
}
