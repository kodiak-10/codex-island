import AppKit
import ImageIO
import ServiceManagement
import UniformTypeIdentifiers
import SwiftUI

extension Phase {
    var tint: Color {
        switch self {
        case .running: Color(red: 0.70, green: 0.63, blue: 1)
        case .waiting: Color(red: 1, green: 0.76, blue: 0.41)
        case .done: Color(red: 0.52, green: 0.86, blue: 0.77)
        case .stopped: Color(red: 1, green: 0.58, blue: 0.63)
        case .unknown: .secondary
        }
    }

    var icon: String {
        switch self {
        case .running: "waveform"
        case .waiting: "bell.badge.fill"
        case .done: "checkmark"
        case .stopped: "stop.fill"
        case .unknown: "minus"
        }
    }
}

@MainActor
final class IslandModel: ObservableObject {
    @Published var tasks: [TaskEntry] = []
    @Published var connected = false
    @Published var workConnected = false
    @Published var snowWork = SnowWork.idle
    @Published var companionStatus = ""
    @Published var expanded = false
    @Published var settings = false
    @Published var showIdle = true { didSet { save("idle", showIdle) } }
    @Published var allDisplays = false { didSet { save("allDisplays", allDisplays) } }
    @Published var enabled = true
    @Published var haptics = true { didSet { save("haptics", haptics) } }
    @Published var approvalCardsEnabled = false { didSet { save("approvalCards", approvalCardsEnabled) } }
    @Published var approvalAccessGranted = false
    @Published var theme = IslandTheme.christmas { didSet { save("theme", theme.rawValue) } }
    static let defaultWidth = 232.0
    static let defaultHeight = 30.0
    @Published var width = defaultWidth { didSet { save("compactWidth", width) } }
    @Published var height = defaultHeight { didSet { save("compactHeight", height) } }
    private var seenResults: [String: Date] = [:]
    private var pendingResults: [TaskEntry] = []

    var running: Int { tasks.filter { $0.phase == .running }.count }
    var waiting: Int { tasks.filter { $0.phase == .waiting }.count }
    var foreground: TaskEntry? { tasks.first { $0.phase.priority < 2 } }
    var recent: TaskEntry? {
        tasks.first { $0.phase == .done && Date().timeIntervalSince($0.changed) < 180 }
    }
    var selected: TaskEntry? { foreground ?? recent }
    var feedbackPhase: Phase? { foreground?.phase ?? (snowWork.isFinished ? .done : nil) }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["idle": true, "allDisplays": false,
                                     "haptics": true, "compactWidth": Self.defaultWidth,
                                     "compactHeight": Self.defaultHeight,
                                     "theme": IslandTheme.christmas.rawValue])
        showIdle = defaults.bool(forKey: "idle")
        allDisplays = defaults.bool(forKey: "allDisplays")
        haptics = defaults.bool(forKey: "haptics")
        approvalCardsEnabled = defaults.bool(forKey: "approvalCards")
        theme = IslandTheme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .christmas
        width = defaults.double(forKey: "compactWidth")
        height = defaults.double(forKey: "compactHeight")
    }

    func accept(_ snapshot: Snapshot, now: Date = Date()) {
        if tasks != snapshot.tasks { tasks = snapshot.tasks }
        if connected != snapshot.connected { connected = snapshot.connected }
        if workConnected != snapshot.workConnected { workConnected = snapshot.workConnected }

        seenResults = seenResults.filter { now.timeIntervalSince($0.value) < 180 }
        for entry in tasks.reversed() where entry.phase == .done
            && now.timeIntervalSince(entry.changed) < 180
            && entry.changed > (seenResults[entry.id] ?? .distantPast) {
            seenResults[entry.id] = entry.changed
            pendingResults.append(entry)
        }
        pendingResults.removeAll { now.timeIntervalSince($0.changed) >= 180 }
        if case .finished(let at, _) = snowWork, now.timeIntervalSince(at) < SnowWork.celebrationTime {
            return
        }

        let next: SnowWork
        if !pendingResults.isEmpty {
            pendingResults.removeFirst()
            let cleared = snowWork.frame(at: now, moving: true).cleared
            next = .finished(at: now, from: snowWork.isFinished ? 0 : cleared)
        } else if running > 0 {
            if case .running = snowWork { return }
            next = .running(since: now)
        } else {
            next = .idle
        }
        if snowWork != next { snowWork = next }
    }

    private func save(_ key: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

struct IslandLayout {
    static let hoverScale = 1.048
    let bodyWidth: CGFloat
    let bodyHeight: CGFloat
    let headerHeight: CGFloat
    let notchWidth: CGFloat
    let topPadding: CGFloat
    let frame: CGRect
    let compactWidths: ClosedRange<Double>
    let compactHeights: ClosedRange<Double>

    var attachesToNotch: Bool { notchWidth > 0 }

    func compactWidth(_ value: Double) -> Double {
        min(compactWidths.upperBound, max(compactWidths.lowerBound, value))
    }

    func compactHeight(_ value: Double) -> Double {
        min(compactHeights.upperBound, max(compactHeights.lowerBound, value))
    }

    init(screen: CGRect, visibleTop: CGFloat, notchTop: CGFloat, notchWidth: CGFloat,
         width: CGFloat, height: CGFloat, expanded: Bool) {
        self.notchWidth = max(0, notchWidth)
        topPadding = notchWidth > 0 ? 0 : 7
        let top = notchWidth > 0 ? screen.maxY : min(screen.maxY - 24, visibleTop) - 3
        let availableWidth = floor((max(100, screen.width - 30) - 22) / Self.hoverScale)
        let minimumWidth = notchWidth > 0 ? ceil(notchWidth) + 76 : 126
        let maximumWidth = min(availableWidth, max(360, minimumWidth + 48))
        compactWidths = min(minimumWidth, maximumWidth - 1)...maximumWidth
        let minimumHeight = max(26, ceil(notchTop) + 1)
        compactHeights = minimumHeight...max(56, minimumHeight + 18)
        bodyWidth = expanded ? min(424, availableWidth)
            : min(compactWidths.upperBound, max(compactWidths.lowerBound, width))
        headerHeight = expanded ? max(36, minimumHeight)
            : min(compactHeights.upperBound, max(compactHeights.lowerBound, height))
        bodyHeight = expanded ? min(435, max(120, top - screen.minY - 42)) : headerHeight
        let windowWidth = ceil(bodyWidth * Self.hoverScale + 22)
        let windowHeight = ceil(bodyHeight * Self.hoverScale + topPadding + 12)
        frame = CGRect(x: screen.midX - windowWidth / 2, y: top - windowHeight,
                       width: windowWidth, height: windowHeight)
    }
}

struct IslandView: View {
    @ObservedObject var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    @State private var hoverPulse = 0
    @State private var lastHaptic = Date.distantPast
    let layout: IslandLayout
    let expanded: Bool
    let toggle: () -> Void
    let openCodex: () -> Void
    let sourceFolder: () -> Void

    private var accent: Color { model.theme.accent }
    private var winter: Bool { model.theme == .christmas }
    private var radius: CGFloat { expanded ? 24 : min(21, layout.headerHeight / 2) }
    var body: some View {
        let allowsMotion = !reduceMotion
        let topRadius = layout.attachesToNotch ? 0 : radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: topRadius,
                                           bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                                           topTrailingRadius: topRadius, style: .circular)
        VStack(spacing: 0) {
            header
            if expanded { dashboard }
        }
        .frame(width: layout.bodyWidth, height: layout.bodyHeight, alignment: .top)
        .background(model.theme.surface, in: shape)
        .clipShape(shape)
        .background {
            shape.fill(.black.opacity(0.32))
                .shadow(color: .black.opacity(0.32), radius: 7, x: 0, y: 3)
        }
        .overlay {
            if winter {
                if !model.snowWork.isFinished {
                    IslandSnowfall(moving: !reduceMotion, notchWidth: expanded ? 0 : layout.notchWidth)
                        .clipShape(shape)
                }
                WinterWorkRim(radius: radius, attachesToNotch: layout.attachesToNotch,
                              state: model.snowWork, moving: !reduceMotion)
            } else {
                shape.strokeBorder(.white.opacity(hovered ? 0.25 : 0.13))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if !expanded, let phase = model.feedbackPhase {
                IslandStatusFeedback(phase: phase, work: model.snowWork, shape: shape,
                                     moving: allowsMotion, compact: layout.attachesToNotch)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .scaleEffect(hovered && !expanded && !reduceMotion ? IslandLayout.hoverScale : 1, anchor: .top)
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: hoverPulse) { content, shift in
            content.offset(x: allowsMotion ? shift : 0)
        } keyframes: { _ in
            LinearKeyframe(-1.1, duration: 0.037)
            LinearKeyframe(1.0, duration: 0.049)
            LinearKeyframe(-0.45, duration: 0.045)
            LinearKeyframe(0, duration: 0.055)
        }
        .contentShape(shape)
        .onHover { inside in
            guard inside != hovered else { return }
            if inside && !expanded && Date().timeIntervalSince(lastHaptic) >= 0.35 {
                lastHaptic = Date()
                if !reduceMotion { hoverPulse += 1 }
                if model.haptics {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            withAnimation(reduceMotion ? nil : .spring(response: 0.27, dampingFraction: 0.61)) {
                hovered = inside
            }
        }
        .padding(.top, layout.topPadding)
        .frame(width: layout.frame.width, height: layout.frame.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        let task = model.selected
        return Button(action: toggle) {
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    if winter {
                        AnimatedSnowman(work: model.snowWork, busy: model.running > 0, moving: !reduceMotion)
                            .overlay(alignment: .bottomTrailing) {
                                if let task {
                                    Circle()
                                        .fill(task.phase.tint)
                                        .frame(width: 5, height: 5)
                                        .overlay { Circle().strokeBorder(.black.opacity(0.5), lineWidth: 0.7) }
                                }
                            }
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: task?.phase.icon ?? "sparkle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(task?.phase.tint ?? accent)
                            .frame(width: 20, height: 22)
                            .accessibilityHidden(true)
                    }
                    if expanded {
                        Text("任务工作台").font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: layout.attachesToNotch ? .infinity : nil, alignment: .leading)
                if layout.attachesToNotch {
                    Color.clear.frame(width: layout.notchWidth + 4).accessibilityHidden(true)
                } else {
                    Spacer(minLength: 8)
                }
                HStack(spacing: 6) {
                    if !layout.attachesToNotch && model.running + model.waiting > 1 && !expanded {
                        Text("\(model.running + model.waiting)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    if expanded || !winter || !layout.attachesToNotch {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(hovered ? accent : .secondary)
                            .accessibilityHidden(true)
                    }
                    if winter { Color.clear.frame(width: 16, height: 16).accessibilityHidden(true) }
                }
                .frame(maxWidth: layout.attachesToNotch ? .infinity : nil, alignment: .trailing)
            }
            .padding(.horizontal, layout.attachesToNotch ? 10 : 15)
            .frame(height: layout.headerHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(expanded ? "收起任务工作台" : "展开任务工作台")
        .accessibilityValue(model.feedbackPhase?.label ?? task?.phase.label ?? "空闲")
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.settings ? "显示设置" : "任务进度")
                        .font(.system(size: 23, weight: .semibold))
                    Text(model.settings ? "调整屏幕顶部的显示方式" : "\(model.running) 项进行中   ·   \(model.waiting) 项待处理")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.settings.toggle()
                } label: {
                    Image(systemName: model.settings ? "list.bullet" : "gearshape")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.settings ? "返回任务列表" : "显示设置")
            }
            if model.settings { settingsPanel } else { taskPanel }
            HStack {
                Text(model.workConnected ? "Work 与桌面对话状态" : (model.connected ? "本地会话已连接" : "桌面对话状态"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: openCodex) {
                    Label(model.waiting > 0 ? "返回应用处理" : "打开 Codex", systemImage: "arrow.up.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(model.waiting > 0 ? Phase.waiting.tint : accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 18)
    }

    private var taskPanel: some View {
        Group {
            if model.tasks.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("暂无可显示的任务").font(.system(size: 14, weight: .semibold))
                    Text("有本地会话或已同步进度时，任务会出现在这里。")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(14)
            } else {
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(Array(model.tasks.prefix(16))) { task in taskRow(task) }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func taskRow(_ task: TaskEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: task.phase.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(task.phase.tint)
                .frame(width: 29, height: 29)
                .background(task.phase.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 5) {
                Text(task.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(task.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 6) {
                    Text(task.source)
                    Text(task.changed, style: .relative)
                }
                .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Text(task.phase.label).font(.system(size: 10, weight: .medium)).foregroundStyle(task.phase.tint)
        }
        .padding(10)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
    }

    private var settingsPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("隐藏灵动岛", isOn: Binding(get: { !model.enabled }, set: { hidden in
                    model.enabled = !hidden
                    if hidden { toggle() }
                }))
                Toggle("空闲时显示", isOn: $model.showIdle)
                Toggle("所有显示器", isOn: $model.allDisplays)
                Toggle("触控设备震动（硬件支持时）", isOn: $model.haptics)
                Toggle("识别 ChatGPT 和 Codex 的审批卡片", isOn: $model.approvalCardsEnabled)
                if model.approvalCardsEnabled && !model.approvalAccessGranted {
                    Button("打开辅助功能设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Phase.waiting.tint)
                    Text("在「隐私与安全性 → 辅助功能」里允许 Codex 灵动岛读取审批按钮状态。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                if !model.companionStatus.isEmpty {
                    Text(model.companionStatus)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Picker("主题", selection: $model.theme) {
                    ForEach(IslandTheme.allCases) { theme in
                        Text(theme.name).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                Divider()
                sizePreview
                HStack {
                    Slider(value: Binding(get: { layout.compactWidth(model.width) }, set: { model.width = $0 }),
                           in: layout.compactWidths, step: 1) { Text("收起宽度") }
                    Text("\(Int(layout.compactWidth(model.width))) pt").monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Slider(value: Binding(get: { layout.compactHeight(model.height) }, set: { model.height = $0 }),
                           in: layout.compactHeights, step: 1) { Text("收起高度") }
                    Text("\(Int(layout.compactHeight(model.height))) pt").monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                HStack {
                    Button("恢复默认大小") {
                        model.width = IslandModel.defaultWidth
                        model.height = IslandModel.defaultHeight
                    }
                    Spacer()
                    Button("打开进度文件夹", action: sourceFolder)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
            }
            .font(.system(size: 12))
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .frame(maxHeight: .infinity)
    }

    private var sizePreview: some View {
        let width = layout.compactWidth(model.width) * 0.7
        let height = layout.compactHeight(model.height) * 0.7
        let radius = min(14, height / 2)
        let topRadius = layout.attachesToNotch ? 0 : radius
        let shape = UnevenRoundedRectangle(topLeadingRadius: topRadius,
                                           bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                                           topTrailingRadius: topRadius)
        return ZStack(alignment: .top) {
            shape.fill(model.theme.surface)
            if layout.attachesToNotch {
                Rectangle()
                    .fill(.black)
                    .frame(width: layout.notchWidth * 0.7, height: (layout.compactHeights.lowerBound - 1) * 0.7)
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: .infinity, minHeight: 46)
        .accessibilityHidden(true)
    }
}

private struct IslandStatusFeedback: View {
    let phase: Phase
    let work: SnowWork
    let shape: UnevenRoundedRectangle
    let moving: Bool
    let compact: Bool

    private var label: String {
        guard compact else { return phase.label }
        switch phase {
        case .running: return "进行"
        case .done: return "完成"
        case .waiting: return "待确认"
        default: return phase.label
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moving || phase == .waiting)) { context in
            let pulse = moving ? emphasis(at: context.date) : 0
            let color = phase.tint
            let edge = LinearGradient(colors: [color.opacity(0.9), color.opacity(0.28), color.opacity(0.94)],
                                      startPoint: .leading, endPoint: .trailing)
            shape.fill(color.opacity(0.06 + 0.15 * pulse))
                .overlay {
                    shape.strokeBorder(edge, lineWidth: 1.7 + 1.2 * pulse)
                }
                .overlay(alignment: .topTrailing) {
                    Text(label)
                        .font(.system(size: compact ? 10 : 11, weight: .bold))
                        .fixedSize()
                        .foregroundStyle(Color(red: 0.07, green: 0.09, blue: 0.13))
                        .padding(.horizontal, compact ? 3 : 6)
                        .padding(.vertical, 1)
                        .background(color, in: Capsule())
                        .padding(.top, 3)
                        .padding(.trailing, 5)
                }
        }
    }

    private func emphasis(at date: Date) -> Double {
        switch work {
        case .idle:
            return 0
        case .running(let since):
            let elapsed = max(0, date.timeIntervalSince(since))
            return max(0, 1 - elapsed / 1.4)
        case .finished(let at, _):
            let elapsed = max(0, date.timeIntervalSince(at))
            let arrival = max(0, 1 - elapsed / 1.6)
            let collision = max(0, 1 - abs(elapsed - 3.55) / 0.72)
            return max(arrival, collision)
        }
    }
}

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class IslandController: NSObject, NSApplicationDelegate {
    private let model = IslandModel()
    private var panels: [NSNumber: IslandPanel] = [:]
    private var expandedDisplay: NSNumber?
    private var status: NSStatusItem?
    private var statusHasPending = false
    private var timer: Timer?
    private var loading = false
    private var outsideClick: Any?
    private var hostObserver: NSObjectProtocol?
    private var reopenObservers: [NSObjectProtocol] = []
    private let hostBundles = Set(["com.openai.codex", "com.openai.chat"])
    private let companion = SMAppService.agent(plistName: "local.kodiak.codex-island.watcher.plist")
    private let queue = DispatchQueue(label: "local.kodiak.codex-island.monitor", qos: .utility)
    private let feedFolder: URL
    private let monitor: Monitor

    override init() {
        let args = CommandLine.arguments
        let standard = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/CodexIsland/Progress")
        if let option = args.firstIndex(of: "--progress"), args.indices.contains(option + 1) {
            feedFolder = URL(fileURLWithPath: args[option + 1], isDirectory: true)
        } else {
            feedFolder = standard
        }
        monitor = Monitor(root: Monitor.localRoot, feedFolder: feedFolder)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status?.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Codex 灵动岛")
        let menu = NSMenu()
        menu.addItem(withTitle: "打开工作台", action: #selector(openDashboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "显示／隐藏灵动岛", action: #selector(toggleVisible), keyEquivalent: "").target = self
        menu.addItem(withTitle: "打开 Codex", action: #selector(openCodex), keyEquivalent: "").target = self
        menu.addItem(withTitle: "检查自动上线设置", action: #selector(openCompanionSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出灵动岛", action: #selector(quit), keyEquivalent: "q").target = self
        status?.menu = menu
        registerCompanion()
        hostObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let id = app?.bundleIdentifier
            Task { @MainActor in
                guard let self, let id, self.hostBundles.contains(id) else { return }
                try? await Task.sleep(for: .milliseconds(500))
                if !self.hostIsRunning { NSApp.terminate(nil) }
            }
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            reopenObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let id = app?.bundleIdentifier
                Task { @MainActor in
                    guard let self, let id, self.hostBundles.contains(id) else { return }
                    self.showIsland()
                }
            })
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.layout() }
        }
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(650))
                refresh()
            }
        }
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.collapse() }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.model.expanded == true { self?.collapse(); return nil }
            return event
        }
        layout()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showIsland()
        return false
    }

    private func showIsland() {
        model.enabled = true
        layout()
    }

    private var hostIsRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            !$0.isTerminated && $0.bundleIdentifier.map(hostBundles.contains) == true
        }
    }

    private func registerCompanion() {
        if companion.status == .notRegistered {
            do { try companion.register() } catch {
                NSLog("CodexIslandWatcher registration failed: %@", String(describing: error))
            }
        }
        updateCompanionStatus()
    }

    private func updateCompanionStatus() {
        let message: String
        let loginWatcherRunning = !NSRunningApplication.runningApplications(
            withBundleIdentifier: "local.kodiak.codex-island.login-watcher"
        ).isEmpty
        switch companion.status {
        case _ where loginWatcherRunning: message = "随 ChatGPT 自动上线已开启"
        case .enabled: message = "随 ChatGPT 自动上线已开启"
        case .requiresApproval: message = "自动上线待开启：系统设置 › 登录项与扩展"
        default: message = "自动上线未开启，可从菜单栏查看设置"
        }
        if model.companionStatus != message { model.companionStatus = message }
    }

    @objc private func openCompanionSettings() {
        registerCompanion()
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func toggleVisible() {
        model.enabled.toggle()
        if !model.enabled { collapse() }
        layout()
    }

    private func refresh() {
        guard !loading else { return }
        loading = true
        let monitor = monitor
        let checkCards = model.approvalCardsEnabled
        let accessGranted = checkCards && ApprovalCards.canReadCards
        if model.approvalAccessGranted != accessGranted { model.approvalAccessGranted = accessGranted }
        queue.async { [weak self] in
            let snapshot = monitor.snapshot(approvalCardsEnabled: accessGranted)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.model.accept(snapshot)
                self.updatePendingStatus()
                self.updateCompanionStatus()
                self.loading = false
                self.layout()
            }
        }
    }

    private func updatePendingStatus() {
        let pending = model.waiting > 0
        guard pending != statusHasPending else { return }
        statusHasPending = pending
        let label = pending ? "灵动岛：有请求待确认" : "Codex 灵动岛"
        status?.button?.image = NSImage(systemSymbolName: pending ? "bell.badge.fill" : "waveform",
                                       accessibilityDescription: label)
        status?.button?.contentTintColor = pending ? .systemOrange : nil
        status?.button?.toolTip = label
    }

    private func layout() {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return }
        let openScreen = screens.first { screen in screenID(screen) == expandedDisplay }
        let targets = model.allDisplays ? screens : [openScreen ?? primary]
        let active = Set(targets.map(screenID))
        for id in Array(panels.keys) where !active.contains(id) {
            panels.removeValue(forKey: id)?.close()
        }
        for screen in targets {
            let id = screenID(screen)
            let expanded = model.expanded && expandedDisplay == id
            let activeIsland = model.enabled && (model.showIdle || model.selected != nil)
            guard expanded || activeIsland else {
                if let panel = panels[id], panel.isVisible { panel.orderOut(nil) }
                continue
            }
            let notchWidth: CGFloat
            if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                notchWidth = max(0, right.minX - left.maxX)
            } else {
                notchWidth = screen.safeAreaInsets.top > 0 ? 180 : 0
            }
            let geometry = IslandLayout(screen: screen.frame, visibleTop: screen.visibleFrame.maxY,
                                        notchTop: screen.safeAreaInsets.top, notchWidth: notchWidth,
                                        width: model.width, height: model.height, expanded: expanded)
            let anchor = geometry.attachesToNotch ? "notch" : "standalone"
            let signature = "\(anchor)-\(geometry.notchWidth)-\(geometry.frame.size)-\(geometry.headerHeight)-\(expanded)"
            let panel = panels[id] ?? makePanel()
            if panel.identifier?.rawValue != signature {
                panel.identifier = NSUserInterfaceItemIdentifier(signature)
                panel.contentView = NSHostingView(rootView: IslandView(model: model, layout: geometry,
                    expanded: expanded, toggle: { [weak self] in self?.toggle(id) },
                    openCodex: { [weak self] in self?.openCodex() },
                    sourceFolder: { [weak self] in self?.openSourceFolder() }))
            }
            panels[id] = panel
            if panel.frame != geometry.frame { panel.setFrame(geometry.frame, display: true) }
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    private func makePanel() -> IslandPanel {
        let panel = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        return panel
    }

    private func screenID(_ screen: NSScreen) -> NSNumber {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber ?? 0
    }

    private func toggle(_ id: NSNumber) {
        if model.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        if model.expanded && expandedDisplay == id { collapse(); return }
        expandedDisplay = id
        model.expanded = true
        layout()
        panels[id]?.makeKey()
    }

    private func collapse() {
        guard model.expanded else { return }
        model.expanded = false
        expandedDisplay = nil
        layout()
    }

    @objc private func openDashboard() {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
                ?? NSScreen.screens.first else { return }
        toggle(screenID(screen))
    }

    @objc private func openCodex() {
        let approvalHost = model.foreground?.id
        let chat = approvalHost == "approval-card-com.openai.chat"
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chat ? "com.openai.chat" : "com.openai.codex")
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.chat") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    private func openSourceFolder() {
        try? FileManager.default.createDirectory(at: feedFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(feedFolder)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

@MainActor
func renderPreview(to directory: URL) {
    let model = IslandModel()
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    for expanded in [false, true] {
        let layout = IslandLayout(screen: screen, visibleTop: 864, notchTop: 36, notchWidth: 180,
                                  width: 300, height: 36, expanded: expanded)
        let view = IslandView(model: model, layout: layout, expanded: expanded,
                              toggle: {}, openCodex: {}, sourceFolder: {})
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let name = expanded ? "winter-expanded.png" : "winter-compact.png"
        let url = directory.appendingPathComponent(name) as CFURL
        guard let image = renderer.cgImage,
              let destination = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("Could not render \(name)") }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("Could not save \(name)") }
    }
}

if CommandLine.arguments.contains("--check-sweep") {
    MainActor.assumeIsolated {
        let model = IslandModel()
        let now = Date()
        let running = TaskEntry(id: "test", title: "Task", detail: "", phase: .running, changed: now, source: "Test")
        model.accept(Snapshot(tasks: [running], connected: true, workConnected: true), now: now)
        precondition(model.snowWork.frame(at: now.addingTimeInterval(2), moving: true).plow != nil)
        let doneAt = now.addingTimeInterval(2)
        let done = TaskEntry(id: "test", title: "Task", detail: "", phase: .done, changed: doneAt, source: "Test")
        model.accept(Snapshot(tasks: [done], connected: true, workConnected: true), now: doneAt)
        let rolling = model.snowWork.frame(at: doneAt.addingTimeInterval(3.1), moving: true)
        let impact = model.snowWork.frame(at: doneAt.addingTimeInterval(3.7), moving: true)
        let finish = model.snowWork.frame(at: doneAt.addingTimeInterval(5), moving: true)
        precondition(rolling.cleared == 1 && (rolling.ball ?? 0) > 1)
        precondition(impact.impact > 0.5 && model.snowWork.isFinished)
        precondition(finish.cleared == 1 && finish.impact == 1 && finish.plow == nil && finish.ball == nil)
        let otherAt = doneAt.addingTimeInterval(1)
        let other = TaskEntry(id: "other", title: "Other task", detail: "", phase: .done, changed: otherAt, source: "Test")
        let simultaneous = Snapshot(tasks: [other, done], connected: true, workConnected: true)
        model.accept(simultaneous, now: otherAt)
        precondition(model.snowWork.isFinished && model.snowWork.frame(at: doneAt.addingTimeInterval(5), moving: true).impact == 1)
        let nextAt = doneAt.addingTimeInterval(5)
        model.accept(Snapshot(tasks: [done], connected: true, workConnected: true), now: nextAt)
        precondition(model.snowWork == .finished(at: nextAt, from: 0))
        model.accept(simultaneous, now: nextAt.addingTimeInterval(5))
        precondition(model.snowWork == .idle)
        model.accept(simultaneous, now: nextAt.addingTimeInterval(181))
        precondition(model.snowWork == .idle)
        let idleDrive = SnowSweep.pass(elapsed: 2, from: 0, drive: 5.4, recover: 1.6)
        let settling = SnowSweep.pass(elapsed: 7, from: 0, drive: 5.4, recover: 1.6)
        let idleEnd = SnowSweep.pass(elapsed: 8, from: 0, drive: 5.4, recover: 1.6)
        precondition(idleDrive.plow != nil && (idleDrive.ball ?? 0) > 0 && idleDrive.cleared > 0)
        precondition(settling.plow == nil && settling.cleared > 0 && settling.cleared < 1)
        precondition(idleEnd.plow == nil && idleEnd.cleared == 0)
        print("sweep=ok full-pass snowball collision, queued results and recovery")
    }
} else if CommandLine.arguments.contains("--check-desktop-events") {
    let now = Date()
    let id = "a7a83c5e-3d76-466a-860d-89d5d56e7a87"
    let log = DesktopActivity()
    let clock = ISO8601DateFormatter()
    clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let start = clock.string(from: now.addingTimeInterval(-3))
    log.ingest("\(start) info [electron-message-handler] chatgpt_conversation_refetch_started conversationId=\(id) reason=missed_messages statusBefore=active", now: now)
    precondition(log.snapshot(now: now).contains(where: { $0.id == id && $0.phase == .running }))
    let finish = clock.string(from: now.addingTimeInterval(-1))
    log.ingest("\(finish) info [electron-message-handler] [desktop-notifications] received turn-complete conversationId=\(id) turnId=test-turn", now: now)
    let duplicate = clock.string(from: now)
    log.ingest("\(duplicate) info [electron-message-handler] [desktop-notifications] received turn-complete conversationId=\(id) turnId=test-turn", now: now)
    let terminal = log.snapshot(now: now).first(where: { $0.id == id })
    precondition(terminal?.phase == .done && (terminal?.changed ?? now) < now)
    let second = "8d89fc69-cd89-40e0-b472-8812285d7f14"
    log.ingest("\(start) info [electron-message-handler] chatgpt_conversation_refetch_completed asyncStatus=3 conversationId=\(second) statusAfter=active", now: now)
    log.ingest("\(finish) info [electron-message-handler] chatgpt_conversation_refetch_completed asyncStatus=null conversationId=\(second) statusAfter=error", now: now)
    precondition(log.snapshot(now: now).contains(where: { $0.id == second && $0.phase == .stopped }))
    let background = "f75e833a-5e68-4322-ae04-d4f63b2ede34"
    let rejected = "25329b38-e836-4e74-9bcd-cc068a3f2410"
    let response = "\(start) info [AppServerConnection] response_routed broadcastFallback=false"
    log.ingest("\(response) conversationId=\(background) errorCode=null hadPending=true method=turn/start", now: now)
    log.ingest("\(response) conversationId=\(rejected) errorCode=-32603 hadPending=true method=turn/start", now: now)
    precondition(log.snapshot(now: now).contains(where: { $0.id == background && $0.phase == .running }))
    precondition(!log.snapshot(now: now).contains(where: { $0.id == rejected }))
    print("desktop-events=ok turn start, readable completion, duplicate rejection")
} else if CommandLine.arguments.contains("--check-pending") {
    let stamp = "2026-12-06T06:00:00Z"
    let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    let monitor = Monitor(root: root, feedFolder: root)
    let start = #"{"timestamp":"\#(stamp)","type":"event_msg","payload":{"type":"turn_started"}}"#
    let request = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"function_call","name":"request_permissions","call_id":"one"}}"#
    let question = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"function_call","name":"request_user_input","call_id":"two"}}"#
    let content = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"function_call_output","call_id":"one"}}"#
    let answer = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"function_call_output","call_id":"two"}}"#
    let done = #"{"timestamp":"\#(stamp)","type":"event_msg","payload":{"type":"turn_complete"}}"#
    let phase = { (events: [String]) in
        monitor.parse(lines: Data(events.joined(separator: "\n").utf8).split(separator: 10).reversed())?.0
    }
    precondition(phase([start, request]) == .waiting)
    precondition(phase([start, request, content]) == .running)
    precondition(phase([start, request, question, answer]) == .waiting)
    precondition(phase([start, request, question, answer, content]) == .running)
    precondition(phase([start, request, done]) == .done)
    print("pending=ok permission, user input, resolution and completion")
} else if CommandLine.arguments.contains("--check-background-turn") {
    let now = Date()
    let clock = ISO8601DateFormatter()
    clock.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let stamp = clock.string(from: now.addingTimeInterval(-1))
    let folder = FileManager.default.temporaryDirectory
    let monitor = Monitor(root: folder, feedFolder: folder)
    let tool = #"{"timestamp":"\#(stamp)","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"one"}}"#
    let done = #"{"timestamp":"\#(stamp)","type":"event_msg","payload":{"type":"task_complete"}}"#
    let tail = Data(tool.utf8).split(separator: 10).reversed()
    precondition(monitor.parse(lines: tail, now: now)?.0 == .running)
    precondition(monitor.parse(lines: tail, now: now.addingTimeInterval(121))?.0 == .unknown)
    precondition(monitor.parse(lines: Data("\(tool)\n\(done)".utf8).split(separator: 10).reversed(), now: now)?.0 == .done)
    MainActor.assumeIsolated {
        let model = IslandModel()
        let finished = TaskEntry(id: "finished", title: "Finished", detail: "", phase: .done, changed: now, source: "Test")
        let running = TaskEntry(id: "background", title: "Background", detail: "", phase: .running, changed: now, source: "Test")
        model.accept(Snapshot(tasks: [finished], connected: true, workConnected: false), now: now)
        precondition(model.feedbackPhase == .done)
        model.accept(Snapshot(tasks: [running, finished], connected: true, workConnected: false), now: now)
        precondition(model.feedbackPhase == .running)
    }
    print("background-turn=ok incomplete tail, expiry, completion and visible running badge")
} else if CommandLine.arguments.contains("--check-approval-cards") {
    precondition(ApprovalCards.matches(["Allow once", "Deny"]))
    precondition(ApprovalCards.matches(["Allow this conversation"]))
    precondition(ApprovalCards.matches(["本次允许", "拒绝"]))
    precondition(!ApprovalCards.matches(["Open", "Cancel"]))
    precondition(!ApprovalCards.matches(["Approve for me", "Deny"]))
    precondition(ApprovalCards().snapshot(enabled: false).isEmpty)
    print("approval-cards=ok enabled controls, Chinese and English labels, unrelated dialogs and opt-out")
} else if CommandLine.arguments.contains("--check-layout") {
    let displaySizes: [(CGRect, CGFloat)] = [
        (CGRect(x: 0, y: 0, width: 1440, height: 900), 0),
        (CGRect(x: 1920, y: -180, width: 1512, height: 982), 38.0),
        (CGRect(x: -1280, y: 144, width: 1280, height: 720), 0)
    ]
    for (screen, notch) in displaySizes {
        for expanded in [false, true] {
            let visibleTop = screen.maxY - max(notch, 25)
            let layout = IslandLayout(screen: screen, visibleTop: visibleTop, notchTop: notch,
                                      notchWidth: notch > 0 ? 185 : 0,
                                      width: 326, height: 40.4, expanded: expanded)
            precondition(screen.contains(layout.frame))
            if notch > 0 {
                precondition(layout.attachesToNotch)
                precondition(layout.frame.maxY == screen.maxY && layout.topPadding == 0)
                precondition(layout.headerHeight > notch && layout.bodyWidth >= 261)
            } else {
                precondition(!layout.attachesToNotch && layout.frame.maxY <= visibleTop - 3)
            }
            precondition(layout.frame.width >= layout.bodyWidth * IslandLayout.hoverScale + 22)
            precondition(layout.frame.height >= layout.bodyHeight * IslandLayout.hoverScale
                         + layout.topPadding + 12)
        }
        let compact = { (width: CGFloat, height: CGFloat) in
            IslandLayout(screen: screen, visibleTop: screen.maxY - max(notch, 25),
                         notchTop: notch, notchWidth: notch > 0 ? 185 : 0,
                         width: width, height: height, expanded: false)
        }
        let smallest = compact(0, 0)
        let larger = compact(smallest.bodyWidth + 16, smallest.bodyHeight + 6)
        precondition(larger.bodyWidth - smallest.bodyWidth == 16)
        precondition(larger.bodyHeight - smallest.bodyHeight == 6)
        precondition(larger.frame.maxY == smallest.frame.maxY)
    }
    print("layout=ok six placements and three independent resize checks")
} else if CommandLine.arguments.contains("--preview"), let directory = CommandLine.arguments.last {
    MainActor.assumeIsolated { renderPreview(to: URL(fileURLWithPath: directory)) }
} else if CommandLine.arguments.contains("--check") {
    let feed = CommandLine.arguments.last ?? "/tmp"
    let monitor = Monitor(root: Monitor.localRoot, feedFolder: URL(fileURLWithPath: feed))
    let snapshot = monitor.snapshot()
    print("local=\(snapshot.connected) work=\(snapshot.workConnected) tasks=\(snapshot.tasks.count)")
    print("work_running=\(snapshot.tasks.filter { $0.source == "ChatGPT Work" && $0.phase == .running }.count)")
    for (key, entries) in Dictionary(grouping: snapshot.tasks, by: { $0.phase.rawValue }).sorted(by: { $0.key < $1.key }) {
        print("\(key)=\(entries.count)")
    }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let controller = IslandController()
        app.delegate = controller
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
