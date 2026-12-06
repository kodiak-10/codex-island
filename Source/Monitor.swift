import Foundation
import SQLite3

enum Phase: String, Codable {
    case running, waiting, done, stopped, unknown

    var label: String {
        switch self {
        case .running: "进行中"
        case .waiting: "等你处理"
        case .done: "已完成"
        case .stopped: "已中止"
        case .unknown: "状态未确认"
        }
    }

    var priority: Int {
        switch self {
        case .waiting: 0
        case .running: 1
        default: 2
        }
    }
}

struct TaskEntry: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let phase: Phase
    let changed: Date
    let source: String
}

struct Feed: Decodable {
    let id: String
    let title: String
    let detail: String
    let phase: Phase
    let changed: Date
}

struct Snapshot {
    var tasks: [TaskEntry]
    var connected: Bool
    var workConnected: Bool
}

final class Monitor: @unchecked Sendable {
    let root: URL
    let feedFolder: URL
    private let iso = ISO8601DateFormatter()
    private let isoFractional = ISO8601DateFormatter()
    private var previousWork: [String: TaskEntry] = [:]
    private var previousUnread: Set<String>?
    private let desktopActivity = DesktopActivity()
    private let approvalCards = ApprovalCards()
    private var cache: [String: (Date, UInt64, (Phase, String, Date)?)] = [:]

    init(root: URL, feedFolder: URL) {
        self.root = root
        self.feedFolder = feedFolder
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    static var localRoot: URL {
        if let path = ProcessInfo.processInfo.environment["CODEX_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }

    private var stateDatabase: URL? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.compactMap { name -> (Int, String)? in
            guard name.hasPrefix("state_"), name.hasSuffix(".sqlite"),
                  let version = Int(name.dropFirst(6).dropLast(7)) else { return nil }
            return (version, name)
        }.max { $0.0 < $1.0 }.map { root.appendingPathComponent($0.1) }
    }

    func snapshot(approvalCardsEnabled: Bool = false) -> Snapshot {
        let local = readLocal()
        var byID = Dictionary(uniqueKeysWithValues: (local ?? []).map { ($0.id, $0) })
        let work = readWork()
        let desktop = desktopActivity.snapshot()
        for task in (work ?? []) + readFeeds() + approvalCards.snapshot(enabled: approvalCardsEnabled) {
            if let prior = byID[task.id], prior.changed > task.changed { continue }
            byID[task.id] = task
        }
        for task in desktop {
            guard let prior = byID[task.id] else {
                byID[task.id] = task
                continue
            }
            if prior.changed > task.changed && prior.phase != .unknown { continue }
            if prior.phase == .done && task.phase == .done
                && abs(prior.changed.timeIntervalSince(task.changed)) < 2 { continue }
            byID[task.id] = TaskEntry(id: task.id, title: prior.title, detail: task.detail,
                                      phase: task.phase, changed: task.changed, source: prior.source)
        }
        let tasks = byID.values.sorted {
            if $0.phase.priority != $1.phase.priority { return $0.phase.priority < $1.phase.priority }
            if $0.changed != $1.changed { return $0.changed > $1.changed }
            return $0.id < $1.id
        }
        return Snapshot(tasks: tasks, connected: local != nil, workConnected: work != nil)
    }

    private func readWork() -> [TaskEntry]? {
        let database = root.appendingPathComponent("sqlite/codex.db")
        var connection: OpaquePointer?
        let result = sqlite3_open_v2(database.path, &connection, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK, let connection else { return nil }
        sqlite3_busy_timeout(connection, 150)

        // The desktop catalog currently reports 3 for running and 4 for completed/unread.
        let hasActiveTurns = sqlite3_table_column_metadata(connection, nil, "active_chat_turns", "thread_id",
                                                           nil, nil, nil, nil, nil) == SQLITE_OK
        let activeColumn = hasActiveTurns ? """
            EXISTS (SELECT 1 FROM active_chat_turns a
                    WHERE a.thread_id = local_thread_catalog.thread_id
                      AND a.observed_at_ms > (strftime('%s','now') - 1800) * 1000)
            """ : "0"
        let sql = """
        SELECT thread_id, display_title, chatgpt_async_status, source_updated_at, \(activeColumn)
        FROM local_thread_catalog
        WHERE source_kind = 'chatgpt' AND missing_candidate = 0
        ORDER BY (chatgpt_async_status = 3 OR chatgpt_async_status = 4) DESC,
                 source_updated_at DESC LIMIT 128
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        let now = Date()
        var current: [String: TaskEntry] = [:]
        var unread = Set<String>()
        var row = sqlite3_step(statement)
        while row == SQLITE_ROW {
            defer { row = sqlite3_step(statement) }
            guard let id = sqlite3_column_text(statement, 0),
                  let title = sqlite3_column_text(statement, 1) else { continue }
            let key = String(cString: id)
            let status = sqlite3_column_int(statement, 2)
            if status == 4 { unread.insert(key) }
            let active = sqlite3_column_int(statement, 4) != 0
            let updated = Date(timeIntervalSince1970: sqlite3_column_double(statement, 3))
            let prior = previousWork[key]
            let phase: Phase
            if status == 3 || active {
                phase = .running
            } else if status == 4 || prior?.phase == .running {
                phase = .done
            } else {
                continue
            }
            let changed: Date
            if phase == .done, prior?.phase == .running
                || (status == 4 && previousUnread?.contains(key) == false) {
                changed = now
            } else if phase == .done, let prior {
                changed = max(updated, prior.changed)
            } else {
                changed = updated
            }
            let entry = TaskEntry(id: key, title: clean(String(cString: title)),
                                  detail: phase == .running ? "ChatGPT 正在处理任务"
                                    : (status == 4 ? "ChatGPT 已报告任务完成" : "ChatGPT 本轮运行已结束"),
                                  phase: phase, changed: changed, source: "ChatGPT Work")
            if current[key]?.changed ?? .distantPast <= changed { current[key] = entry }
        }
        guard row == SQLITE_DONE else { return nil }
        previousUnread = unread
        // Opening a finished thread may clear the unread badge before the acknowledgement ends.
        for old in previousWork.values where current[old.id] == nil && old.phase == .done
            && now.timeIntervalSince(old.changed) < 180 {
            current[old.id] = old
        }
        previousWork = current
        return Array(current.values)
    }

    private func readLocal() -> [TaskEntry]? {
        guard let database = stateDatabase else { return nil }
        var connection: OpaquePointer?
        let result = sqlite3_open_v2(database.path, &connection, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK, let connection else { return nil }
        sqlite3_busy_timeout(connection, 150)
        let sql = """
        SELECT id, COALESCE(NULLIF(name,''), NULLIF(preview,''), NULLIF(title,''), 'Codex 任务'), rollout_path
        FROM threads WHERE archived = 0 AND source IN ('cli', 'vscode', '{"custom":"atlas"}', '{"custom":"chatgpt"}')
        ORDER BY updated_at DESC LIMIT 32
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        var entries: [TaskEntry] = []
        var activePaths = Set<String>()
        var row = sqlite3_step(statement)
        while row == SQLITE_ROW {
            defer { row = sqlite3_step(statement) }
            guard let rawID = sqlite3_column_text(statement, 0),
                  let rawTitle = sqlite3_column_text(statement, 1),
                  let rawPath = sqlite3_column_text(statement, 2) else { continue }
            let url = URL(fileURLWithPath: String(cString: rawPath)).resolvingSymlinksInPath()
            let sessions = root.appendingPathComponent("sessions").resolvingSymlinksInPath().path
            guard url.path.hasPrefix(sessions + "/"), url.pathExtension == "jsonl" else { continue }
            activePaths.insert(url.path)
            guard let (phase, detail, changed) = readRollout(url) else { continue }
            let expired = phase == .running && Date().timeIntervalSince(changed) > 900
            entries.append(TaskEntry(id: String(cString: rawID), title: clean(String(cString: rawTitle)),
                                     detail: expired ? "最近 15 分钟未收到本地事件" : detail,
                                     phase: expired ? .unknown : phase, changed: changed, source: "本地会话"))
        }
        cache = cache.filter { activePaths.contains($0.key) }
        return row == SQLITE_DONE ? entries : nil
    }

    private func readRollout(_ url: URL) -> (Phase, String, Date)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attrs[.modificationDate] as? Date,
              let size = (attrs[.size] as? NSNumber)?.uint64Value else { return nil }
        if let saved = cache[url.path], saved.0 == modified, saved.1 == size { return saved.2 }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let offset = size > 1_048_576 ? size - 1_048_576 : 0
        do { try handle.seek(toOffset: offset) } catch { return nil }
        guard let data = try? handle.read(upToCount: 1_048_576) else { return nil }
        var lines = data.split(separator: 10)
        if offset > 0, !lines.isEmpty { lines.removeFirst() }
        let value = parse(lines: lines.reversed())
        cache[url.path] = (modified, size, value)
        return value
    }

    func parse<S: Sequence>(lines: S, now: Date = Date()) -> (Phase, String, Date)? where S.Element == Data.SubSequence {
        var activity: (String, Date)?
        var answeredCalls = Set<String>()
        for line in lines {
            guard let event = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  let category = event["type"] as? String,
                  let payload = event["payload"] as? [String: Any],
                  let kind = payload["type"] as? String,
                  let stamp = event["timestamp"] as? String,
                  let date = isoFractional.date(from: stamp) ?? iso.date(from: stamp) else { continue }

            if category == "event_msg" {
                switch kind {
                case "task_complete", "turn_complete": return (.done, "本轮任务已完成", date)
                case "turn_aborted", "task_failed": return (.stopped, "本轮任务已中止", date)
                case "task_started", "turn_started":
                    return (.running, activity?.0 ?? "正在处理任务", activity?.1 ?? date)
                case "agent_message" where (payload["phase"] as? String) == "commentary":
                    if activity == nil, let message = payload["message"] as? String {
                        activity = (clean(message), date)
                    }
                case "token_count":
                    if activity == nil { activity = ("正在处理任务", date) }
                default: break
                }
            }
            if category == "response_item", let callID = payload["call_id"] as? String {
                if kind == "function_call_output" || kind == "custom_tool_call_output" {
                    answeredCalls.insert(callID)
                } else if kind == "function_call", !answeredCalls.contains(callID) {
                    let name = payload["name"] as? String
                    if name == "request_user_input" {
                        return (.waiting, "需要你回答一个问题", date)
                    }
                    if name == "request_permissions" {
                        return (.waiting, "需要你确认操作权限", date)
                    }
                }
            }
            if category == "response_item", activity == nil {
                switch kind {
                case "function_call", "custom_tool_call", "function_call_output", "custom_tool_call_output":
                    activity = ("正在调用工具", date)
                case "reasoning":
                    activity = ("正在处理任务", date)
                case "message" where (payload["phase"] as? String) == "commentary":
                    if let content = payload["content"] as? [[String: Any]],
                          let message = content.compactMap({ $0["text"] as? String }).first {
                        activity = (clean(message), date)
                    }
                default: break
                }
            }
        }
        // Large rollouts can push the start record outside the read window.
        return activity.map { detail, changed in
            let age = now.timeIntervalSince(changed)
            return (age >= -5 && age < 120 ? .running : .unknown, detail, changed)
        }
    }

    private func readFeeds() -> [TaskEntry] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: feedFolder,
                        includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                        options: [.skipsHiddenFiles])) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return urls.filter { $0.pathExtension == "json" }.prefix(64).compactMap { url in
            guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, let bytes = info.fileSize, bytes < 8192,
                  let data = try? Data(contentsOf: url), let feed = try? decoder.decode(Feed.self, from: data),
                  !feed.id.isEmpty, !feed.title.isEmpty else { return nil }
            let expired = feed.phase == .running && Date().timeIntervalSince(feed.changed) > 900
            return TaskEntry(id: feed.id, title: clean(feed.title),
                             detail: expired ? "最近 15 分钟未收到进度更新" : clean(feed.detail),
                             phase: expired ? .unknown : feed.phase, changed: feed.changed, source: "已同步进度")
        }
    }
}

func clean(_ text: String) -> String {
    String(text.prefix(600).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(140))
}
