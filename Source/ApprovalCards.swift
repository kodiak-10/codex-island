import AppKit
import ApplicationServices

/// Read enabled approval controls in the two supported apps after the user grants access.
final class ApprovalCards {
    private static let hosts = ["com.openai.codex", "com.openai.chat"]
    private var lastScan = Date.distantPast
    private var pending: [String: TaskEntry] = [:]

    static var canReadCards: Bool { AXIsProcessTrusted() }

    func snapshot(enabled: Bool, now: Date = Date()) -> [TaskEntry] {
        guard enabled, Self.canReadCards else {
            pending.removeAll()
            lastScan = .distantPast
            return []
        }
        guard now.timeIntervalSince(lastScan) >= 1.2 else { return Array(pending.values) }
        lastScan = now
        var current: [String: TaskEntry] = [:]
        for bundle in Self.hosts {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                where !app.isTerminated {
                let root = AXUIElementCreateApplication(app.processIdentifier)
                AXUIElementSetMessagingTimeout(root, 0.05)
                if containsCard(in: root) {
                    let id = "approval-card-" + bundle
                    current[id] = pending[id] ?? TaskEntry(
                        id: id, title: app.localizedName ?? "ChatGPT / Codex",
                        detail: "有操作等待你确认", phase: .waiting, changed: now, source: "审批卡片")
                    break
                }
            }
        }
        pending = current
        return Array(current.values)
    }

    static func matches(_ labels: [String]) -> Bool {
        let names = Set(labels.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased().replacingOccurrences(of: "’", with: "'")
        })
        if !names.isDisjoint(with: [
            "allow this conversation", "always allow this app", "allow for this chat",
            "允许此对话", "允许此会话", "允许本次对话", "始终允许此应用", "始终允许此 App".lowercased(),
            "允許此對話", "一律允許此 App".lowercased()
        ]) { return true }
        let allow: Set<String> = [
            "allow once", "allow this time", "allow", "approve", "approve request",
            "允许一次", "仅允许一次", "仅本次允许", "本次允许", "允许", "批准", "允許一次", "允許"
        ]
        let deny: Set<String> = [
            "deny", "don't allow", "decline", "reject", "deny request",
            "拒绝", "不允许", "不允許", "拒絕"
        ]
        return !names.isDisjoint(with: allow) && !names.isDisjoint(with: deny)
    }

    private func containsCard(in app: AXUIElement) -> Bool {
        let start = ProcessInfo.processInfo.systemUptime
        let windows: [AXUIElement] = attribute(kAXWindowsAttribute, in: app) ?? []
        var stack = windows.reversed().map { ($0, -1, -1) }
        var scopes: [Int: [String]] = [:]
        var nodes = 0
        while let (element, parent, grandparent) = stack.popLast(),
              nodes < 1700, ProcessInfo.processInfo.systemUptime - start < 0.4 {
            nodes += 1
            let role: String = attribute(kAXRoleAttribute, in: element) ?? ""
            if role == kAXButtonRole {
                let enabled: Bool = attribute(kAXEnabledAttribute, in: element) ?? false
                guard enabled else { continue }
                let title: String? = attribute(kAXTitleAttribute, in: element)
                let description: String? = attribute(kAXDescriptionAttribute, in: element)
                let names = [title, description].compactMap { $0 }
                if Self.matches(names) { return true }
                for scope in [parent, grandparent] where scope >= 0 {
                    scopes[scope, default: []].append(contentsOf: names)
                    if Self.matches(scopes[scope] ?? []) { return true }
                }
                continue
            }
            if role == kAXStaticTextRole || role == kAXTextAreaRole || role == kAXImageRole { continue }
            let children: [AXUIElement] = attribute(kAXChildrenAttribute, in: element) ?? []
            stack.append(contentsOf: children.suffix(75).map { ($0, nodes, parent) })
        }
        return false
    }

    private func attribute<T>(_ name: String, in element: AXUIElement) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
