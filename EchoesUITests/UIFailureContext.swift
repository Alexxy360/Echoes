import XCTest

/// Failure-only context for synthetic UI fixtures; no app or device account data.
@MainActor enum UIFailureContext {
    static func describe(_ app: XCUIApplication, since launchedAt: TimeInterval, ids: [String]) -> String {
        let elapsed = Int(ProcessInfo.processInfo.systemUptime - launchedAt)
        let states = ids.map { id -> String in
            let value = app.descendants(matching: .any).matching(identifier: id).firstMatch
            guard value.exists else { return id + "=absent" }
            let label = value.label.prefix(160)
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\r", with: "\\r")
            return "\(id)={enabled:\(value.isEnabled),frame:\(value.frame),label:\(label)}"
        }
        return "elapsedSinceLaunch=\(elapsed)s; " + states.joined(separator: "; ")
    }
}
