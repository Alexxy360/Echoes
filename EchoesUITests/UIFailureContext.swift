import XCTest

/// Failure-only context for synthetic UI fixtures; no app or device account data.
@MainActor enum UIFailureContext {
    static func describe(_ app: XCUIApplication, since launchedAt: TimeInterval, ids: [String]) -> String {
        let elapsed = Int(ProcessInfo.processInfo.systemUptime - launchedAt)
        guard let root = try? app.snapshot() else {
            return "elapsedSinceLaunch=\(elapsed)s; hierarchyUnavailable"
        }
        let wanted = Set(ids)
        var matches: [String: any XCUIElementSnapshot] = [:]
        var pending: [any XCUIElementSnapshot] = [root]
        while let node = pending.popLast() {
            if wanted.contains(node.identifier), matches[node.identifier] == nil {
                matches[node.identifier] = node
            }
            pending.append(contentsOf: node.children.reversed())
        }
        let states = ids.map { id -> String in
            guard let value = matches[id] else { return id + "=absent" }
            let label = value.label.prefix(160)
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\r", with: "\\r")
            let state = (value.value as? String ?? "").prefix(160)
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\r", with: "\\r")
            return "\(id)={enabled:\(value.isEnabled),frame:\(value.frame),value:\(state),label:\(label)}"
        }
        return "elapsedSinceLaunch=\(elapsed)s; " + states.joined(separator: "; ")
    }
}
