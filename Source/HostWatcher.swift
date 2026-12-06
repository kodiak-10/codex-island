import AppKit
#if LOGIN_APP
import ServiceManagement
#endif

let hostIDs = Set(["com.openai.codex", "com.openai.chat"])
let ownID = "local.kodiak.codex-island"

@MainActor
final class HostWatcher {
    private let workspace = NSWorkspace.shared
    private let islandURL: URL
    private var observers: [NSObjectProtocol] = []
    private var runningObserver: NSKeyValueObservation?
    private var opening = false

    init() {
        #if LOGIN_APP
        islandURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/CodexIsland.app")
        #else
        islandURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #endif
    }

    func start() {
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in names {
            observers.append(workspace.notificationCenter.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                guard let id = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?
                    .bundleIdentifier, hostIDs.contains(id) else { return }
                Task { @MainActor in self?.openIsland() }
            })
        }
        runningObserver = workspace.observe(\.runningApplications, options: [.old, .new]) {
            [weak self] _, change in
            func hostPIDs(_ apps: [NSRunningApplication]?) -> Set<pid_t> {
                Set((apps ?? []).filter {
                    $0.bundleIdentifier.map(hostIDs.contains) == true
                }.map(\.processIdentifier))
            }
            let old = hostPIDs(change.oldValue)
            let new = hostPIDs(change.newValue)
            if !new.subtracting(old).isEmpty {
                Task { @MainActor in self?.openIsland() }
            }
        }
        #if LOGIN_APP
        if SMAppService.mainApp.status == .notRegistered {
            do { try SMAppService.mainApp.register() } catch {
                NSLog("Codex Island login registration failed: %@", String(describing: error))
            }
        }
        #endif
        openIsland()
    }

    private func openIsland() {
        guard !opening, workspace.runningApplications.contains(where: {
            !$0.isTerminated && $0.bundleIdentifier.map(hostIDs.contains) == true
        }), NSRunningApplication.runningApplications(withBundleIdentifier: ownID).isEmpty else { return }
        opening = true
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.createsNewApplicationInstance = false
        workspace.openApplication(at: islandURL, configuration: configuration) { [weak self] _, _ in
            Task { @MainActor in self?.opening = false }
        }
    }
}

MainActor.assumeIsolated {
    let watcher = HostWatcher()
    watcher.start()
    withExtendedLifetime(watcher) {
        #if LOGIN_APP
        NSApplication.shared.setActivationPolicy(.prohibited)
        NSApplication.shared.run()
        #else
        RunLoop.main.run()
        #endif
    }
}
