import Foundation

/// Read only the date, event kind, and conversation identifier from the desktop log.
final class DesktopActivity {
    private struct Journal {
        var size: UInt64 = 0
        var pending = Data()
        var identity: UInt64 = 0
    }

    private let root: URL
    private let clock = ISO8601DateFormatter()
    private let activityLifetime: TimeInterval = 2700
    private var journals: [URL: Journal] = [:]
    private var events: [String: TaskEntry] = [:]
    private var observedTurns: [String: Date] = [:]

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/com.openai.codex")) {
        self.root = root
        clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func snapshot(now: Date = Date()) -> [TaskEntry] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let files = [now, now.addingTimeInterval(-86400)].flatMap { date -> [URL] in
            let day = calendar.dateComponents([.year, .month, .day], from: date)
            let path = String(format: "%04d/%02d/%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
            let folder = root.appendingPathComponent(path)
            return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        }.filter { $0.lastPathComponent.hasPrefix("codex-desktop-") && $0.pathExtension == "log" }

        let candidates = files.compactMap { url -> (URL, Date, UInt64, UInt64)? in
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  attrs[.type] as? FileAttributeType == .typeRegular,
                  let modified = attrs[.modificationDate] as? Date,
                  let size = attrs[.size] as? NSNumber else { return nil }
            let identity = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
            return (url, modified, size.uint64Value, identity)
        }.filter { now.timeIntervalSince($0.1) < activityLifetime }
         .sorted { $0.1 > $1.1 }.prefix(12)

        let paths = Set(candidates.map { $0.0 })
        journals = journals.filter { paths.contains($0.key) }
        for (url, _, size, identity) in candidates.reversed() {
            let existing = journals[url]
            if existing?.size == size && existing?.identity == identity { continue }
            guard let handle = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? handle.close() }
            let continuing = existing?.identity == identity && (existing?.size ?? 0) <= size
            let previousSize = continuing ? existing?.size ?? 0 : 0
            let start = max(previousSize, size > 1_048_576 ? size - 1_048_576 : 0)
            do {
                try handle.seek(toOffset: start)
                let read = try handle.read(upToCount: Int(size - start)) ?? Data()
                var data = start == previousSize && continuing ? existing?.pending ?? Data() : Data()
                data.append(read)
                if start > previousSize, let newline = data.firstIndex(of: 10) {
                    data.removeSubrange(...newline)
                }
                if let end = data.lastIndex(of: 10) {
                    for line in data[...end].split(separator: 10) {
                        ingest(String(decoding: line, as: UTF8.self), now: now)
                    }
                    data.removeSubrange(...end)
                }
                journals[url] = Journal(size: start + UInt64(read.count),
                                        pending: data.count < 32_768 ? data : Data(), identity: identity)
            } catch {}
        }
        events = events.filter { now.timeIntervalSince($0.value.changed) < ($0.value.phase == .running ? activityLifetime : 180) }
        observedTurns = observedTurns.filter { now.timeIntervalSince($0.value) < activityLifetime }
        return Array(events.values)
    }

    func ingest(_ line: String, now: Date) {
        let complete = line.contains("[desktop-notifications] received turn-complete conversationId=")
        let acceptedStart = line.contains("[AppServerConnection] response_routed ")
            && field("method", in: line) == "turn/start"
            && field("hadPending", in: line) == "true"
            && field("errorCode", in: line) == "null"
        let refetch = line.contains("chatgpt_conversation_refetch_completed asyncStatus=")
        let activeRefetch = line.contains("chatgpt_conversation_refetch_started ")
            && field("statusBefore", in: line) == "active"
        guard complete || acceptedStart || refetch || activeRefetch, let time = line.split(separator: " ").first,
              let date = clock.date(from: String(time)), now.timeIntervalSince(date) < (complete ? 180 : activityLifetime),
              date.timeIntervalSince(now) < 5,
              let id = field("conversationId", in: line), UUID(uuidString: id) != nil else { return }
        if complete, let turn = field("turnId", in: line) {
            if observedTurns[turn] != nil { return }
            observedTurns[turn] = date
        }
        let previous = events[id]
        let phase: Phase
        let asyncStatus = field("asyncStatus", in: line)
        let statusAfter = field("statusAfter", in: line)
        if complete || asyncStatus == "4" {
            phase = .done
        } else if acceptedStart || activeRefetch || statusAfter == "active" || asyncStatus == "3" {
            phase = .running
        } else if previous?.phase == .running && statusAfter == "error" {
            phase = .stopped
        } else if previous?.phase == .running && asyncStatus == "null" {
            phase = .done
        } else {
            return
        }
        if let previous, previous.changed >= date
            || (previous.phase == .done && phase == .done && (!complete || date.timeIntervalSince(previous.changed) < 2)) { return }
        events[id] = TaskEntry(id: id, title: "ChatGPT 对话",
                               detail: phase == .running ? "桌面端报告对话正在处理" : phase.label,
                               phase: phase, changed: date, source: "桌面对话事件")
    }

    private func field(_ key: String, in line: String) -> String? {
        guard let split = line.range(of: " " + key + "=") else { return nil }
        return line[split.upperBound...].split(separator: " ").first.map(String.init)
    }
}
