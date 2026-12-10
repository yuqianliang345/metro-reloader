import AppKit
import Combine
import SwiftUI

enum GlassAppearanceMode: String, CaseIterable, Sendable {
    case regular
    case clear
}

struct MetroInstance: Identifiable, Equatable, Hashable, Sendable {
    let port: Int
    let projectName: String?
    let isRunning: Bool

    var id: Int { port }

    var displayLabel: String {
        if let projectName, !projectName.isEmpty {
            return "\(projectName) :\(port)"
        }
        return "localhost:\(port)"
    }
}

enum MetroActionResult: Equatable, Sendable {
    case idle
    case working(String)
    case success(String)
    case failure(String)
}

struct ListeningProcess: Sendable {
    let pid: Int
    let port: Int
}

@MainActor
final class MetroMonitor: ObservableObject {
    @Published var instances: [MetroInstance] = [
        MetroInstance(port: 8081, projectName: nil, isRunning: false)
    ]
    @Published var selectedPort: Int = 8081
    @Published var customPorts: [Int] = []
    @Published var actionResult: MetroActionResult = .idle
    @Published var isScanning: Bool = false
    @Published var glassMode: GlassAppearanceMode = .regular

    private var scanTimer: Timer?
    private var resetFeedbackTask: Task<Void, Never>?
    private let customPortsKey = "MetroReloader.customPorts"
    private let selectedPortKey = "MetroReloader.selectedPort"
    private let glassModeKey = "MetroReloader.glassMode"

    init() {
        let savedCustom = UserDefaults.standard.array(forKey: customPortsKey) as? [Int] ?? []
        customPorts = savedCustom.filter { (1...65535).contains($0) }
        let savedSelected = UserDefaults.standard.integer(forKey: selectedPortKey)
        if (1...65535).contains(savedSelected) {
            selectedPort = savedSelected
        }
        if let savedGlass = UserDefaults.standard.string(forKey: glassModeKey),
           let mode = GlassAppearanceMode(rawValue: savedGlass) {
            glassMode = mode
        }
    }

    func toggleGlassMode() {
        glassMode = glassMode == .regular ? .clear : .regular
        UserDefaults.standard.set(glassMode.rawValue, forKey: glassModeKey)
    }

    var activeInstance: MetroInstance {
        instances.first(where: { $0.port == selectedPort })
            ?? instances.first
            ?? MetroInstance(port: selectedPort, projectName: nil, isRunning: false)
    }

    func startMonitoring() {
        Task { await refreshInstances() }
        scanTimer?.invalidate()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshInstances()
            }
        }
    }

    func stopMonitoring() {
        scanTimer?.invalidate()
        scanTimer = nil
    }

    func selectPort(_ port: Int) {
        selectedPort = port
        UserDefaults.standard.set(port, forKey: selectedPortKey)
        Task { await refreshInstances() }
    }

    func addCustomPort(_ port: Int) {
        guard (1...65535).contains(port) else { return }
        if !customPorts.contains(port) {
            customPorts.append(port)
            UserDefaults.standard.set(customPorts, forKey: customPortsKey)
        }
        selectPort(port)
    }

    func refreshInstances() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        let extraPortsSnapshot = customPorts
        let discovered = await Task.detached(priority: .utility) {
            await Self.discoverMetroInstances(extraPorts: extraPortsSnapshot)
        }.value

        if discovered.isEmpty {
            let fallbackPort = customPorts.first ?? 8081
            instances = [MetroInstance(port: fallbackPort, projectName: nil, isRunning: false)]
            return
        }

        instances = discovered
        if let current = discovered.first(where: { $0.port == selectedPort }), current.isRunning {
            return
        }
        if let firstRunning = discovered.first(where: { $0.isRunning }) {
            if !(discovered.first(where: { $0.port == selectedPort })?.isRunning ?? false) {
                selectedPort = firstRunning.port
                UserDefaults.standard.set(firstRunning.port, forKey: selectedPortKey)
            }
        }
    }

    func triggerReload() {
        let targetPort = activeInstance.port
        performAction(workingText: "Reloading :\(targetPort)...") {
            try await Self.sendMetroCommand(port: targetPort, path: "reload", wsMethod: "reload")
            return "Reloaded"
        }
    }

    func triggerDevMenu() {
        let targetPort = activeInstance.port
        performAction(workingText: "Opening Dev Menu...") {
            try await Self.sendMetroCommand(port: targetPort, path: "devmenu", wsMethod: "devMenu")
            return "Menu Sent"
        }
    }

    func triggerDevTools() {
        let targetPort = activeInstance.port
        performAction(workingText: "Opening DevTools...") {
            try await Self.sendOpenDebugger(port: targetPort)
            return "DevTools Sent"
        }
    }

    private func performAction(
        workingText: String,
        operation: @escaping @Sendable () async throws -> String
    ) {
        resetFeedbackTask?.cancel()
        actionResult = .working(workingText)

        Task {
            do {
                let message = try await operation()
                actionResult = .success(message)
                await refreshInstances()
            } catch {
                actionResult = .failure(error.localizedDescription)
                await refreshInstances()
            }

            resetFeedbackTask = Task {
                try? await Task.sleep(for: .seconds(2.2))
                if !Task.isCancelled {
                    actionResult = .idle
                }
            }
        }
    }

    private nonisolated static func discoverMetroInstances(extraPorts: [Int]) async -> [MetroInstance] {
        let processes = scanListeningProcesses()
        var pidByPort: [Int: Int] = [:]
        for proc in processes {
            if pidByPort[proc.port] == nil {
                pidByPort[proc.port] = proc.pid
            }
        }

        var candidatePorts = Set([8081, 8082, 8083, 8084, 8085, 8088, 19000, 19001])
        for port in extraPorts {
            candidatePorts.insert(port)
        }
        for port in pidByPort.keys {
            candidatePorts.insert(port)
        }

        let sortedCandidates = candidatePorts.sorted()
        var running: [MetroInstance] = []

        await withTaskGroup(of: MetroInstance?.self) { group in
            for port in sortedCandidates {
                let pid = pidByPort[port]
                group.addTask {
                    let online = await checkMetroStatus(port: port)
                    guard online else { return nil }
                    let projectName = pid.flatMap { lookupWorkingDirectoryName(pid: $0) }
                    return MetroInstance(port: port, projectName: projectName, isRunning: true)
                }
            }
            for await item in group {
                if let item {
                    running.append(item)
                }
            }
        }

        running.sort { $0.port < $1.port }
        if !running.isEmpty {
            return running
        }
        return [MetroInstance(port: 8081, projectName: nil, isRunning: false)]
    }

    private nonisolated static func scanListeningProcesses() -> [ListeningProcess] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return [] }

            var results: [ListeningProcess] = []
            var currentPid: Int?
            var currentCommand: String = ""

            for line in output.split(separator: "\n") {
                guard let prefix = line.first else { continue }
                let value = String(line.dropFirst())
                switch prefix {
                case "p":
                    currentPid = Int(value)
                    currentCommand = ""
                case "c":
                    currentCommand = value.lowercased()
                case "n":
                    guard let pid = currentPid else { continue }
                    let isRuntime = currentCommand.contains("node")
                        || currentCommand.contains("bun")
                        || currentCommand.contains("deno")
                        || currentCommand.contains("metro")
                    guard isRuntime else { continue }
                    if let colonIndex = value.lastIndex(of: ":") {
                        let portString = value[value.index(after: colonIndex)...]
                        if let port = Int(portString), (1...65535).contains(port) {
                            results.append(ListeningProcess(pid: pid, port: port))
                        }
                    }
                default:
                    break
                }
            }
            return results
        } catch {
            return []
        }
    }

    private nonisolated static func lookupWorkingDirectoryName(pid: Int) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-a", "-p", "\(pid)", "-d", "cwd", "-Fn"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard let output = String(data: data, encoding: .utf8) else { return nil }
            for line in output.split(separator: "\n") where line.hasPrefix("n/") {
                let path = String(line.dropFirst())
                let folderName = URL(fileURLWithPath: path).lastPathComponent
                if !folderName.isEmpty && folderName != "/" {
                    return folderName
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    private nonisolated static func checkMetroStatus(port: Int) async -> Bool {
        guard let url = URL(string: "http://127.0.0.1:\(port)/status") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 0.6

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return false
            }
            let text = String(data: data, encoding: .utf8) ?? ""
            return text.contains("packager-status:running")
        } catch {
            return false
        }
    }

    private nonisolated static func sendMetroCommand(
        port: Int,
        path: String,
        wsMethod: String
    ) async throws {
        let isAlive = await checkMetroStatus(port: port)
        guard isAlive else {
            throw NSError(
                domain: "MetroReloader",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "未运行 :\(port)"]
            )
        }

        guard let url = URL(string: "http://127.0.0.1:\(port)/\(path)") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 2.0

        let (_, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
           (200...299).contains(httpResponse.statusCode) {
            return
        }

        try await sendViaWebSocket(port: port, method: wsMethod)
    }

    private nonisolated static func sendOpenDebugger(port: Int) async throws {
        let isAlive = await checkMetroStatus(port: port)
        guard isAlive else {
            throw NSError(
                domain: "MetroReloader",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "未运行 :\(port)"]
            )
        }

        guard let url = URL(string: "http://127.0.0.1:\(port)/open-debugger") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3.0

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if httpResponse.statusCode == 404 {
            throw NSError(
                domain: "MetroReloader",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "不支持 DevTools"]
            )
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }

    private nonisolated static func sendViaWebSocket(port: Int, method: String) async throws {
        guard let wsUrl = URL(string: "ws://127.0.0.1:\(port)/message") else {
            throw URLError(.badURL)
        }
        let session = URLSession(configuration: .ephemeral)
        let task = session.webSocketTask(with: wsUrl)
        task.resume()
        defer {
            task.cancel(with: .goingAway, reason: nil)
            session.invalidateAndCancel()
        }

        let payload = "{\"version\":2,\"method\":\"\(method)\"}"
        try await task.send(.string(payload))
        try? await Task.sleep(for: .milliseconds(120))
    }
}

struct GlassCapsuleActionModifier: ViewModifier {
    let prominent: Bool
    let tint: Color?
    let isCircle: Bool

    func body(content: Content) -> some View {
        #if LIQUID_GLASS_SDK
        if #available(macOS 26.0, *) {
            if prominent {
                content
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(isCircle ? .circle : .capsule)
                    .tint(tint ?? .accentColor)
            } else {
                content
                    .buttonStyle(.glass)
                    .buttonBorderShape(isCircle ? .circle : .capsule)
            }
        } else {
            fallbackButtonStyle(content: content)
        }
        #else
        fallbackButtonStyle(content: content)
        #endif
    }

    @ViewBuilder
    private func fallbackButtonStyle(content: Content) -> some View {
        content
            .buttonStyle(.plain)
            .background(
                prominent
                    ? AnyShapeStyle((tint ?? Color.accentColor).opacity(0.88))
                    : AnyShapeStyle(Color.primary.opacity(0.10)),
                in: RoundedRectangle(cornerRadius: isCircle ? 11 : 14, style: .continuous)
            )
            .foregroundStyle(prominent ? Color.white : Color.primary)
    }
}

struct FloatingOverlayView: View {
    @ObservedObject var monitor: MetroMonitor
    let onGlassModeChanged: (GlassAppearanceMode) -> Void
    let onHideToMenuBar: () -> Void
    let onPromptCustomPort: () -> Void

    var body: some View {
        Group {
            #if LIQUID_GLASS_SDK
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    cardContent
                }
            } else {
                cardContent
            }
            #else
            cardContent
            #endif
        }
        .padding(12)
        .frame(width: 276)
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: monitor.actionResult)
        .animation(.easeInOut(duration: 0.18), value: monitor.activeInstance.isRunning)
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow
            actionRow
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(monitor.instances) { instance in
                    Button {
                        monitor.selectPort(instance.port)
                    } label: {
                        HStack {
                            Text(instance.displayLabel)
                            if instance.port == monitor.activeInstance.port {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
                Divider()
                Button("刷新扫描 Metro") {
                    Task { await monitor.refreshInstances() }
                }
                Button("添加自定义端口...") {
                    onPromptCustomPort()
                }
                Divider()
                Button(monitor.glassMode == .regular ? "切换为清透玻璃" : "切换为标准玻璃") {
                    monitor.toggleGlassMode()
                    onGlassModeChanged(monitor.glassMode)
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(monitor.activeInstance.isRunning ? Color.green : Color.secondary.opacity(0.5))
                        .shadow(
                            color: monitor.activeInstance.isRunning ? Color.green.opacity(0.65) : .clear,
                            radius: 4
                        )
                        .frame(width: 7, height: 7)
                    Text(monitor.activeInstance.displayLabel)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Spacer(minLength: 4)

            Button {
                onHideToMenuBar()
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 20, height: 20)
            }
            .modifier(GlassCapsuleActionModifier(prominent: false, tint: nil, isCircle: true))
            .help("收起到菜单栏")
        }
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            Button {
                monitor.triggerReload()
            } label: {
                HStack(spacing: 5) {
                    reloadLeadingIcon
                    Text(reloadButtonTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
            }
            .modifier(GlassCapsuleActionModifier(prominent: true, tint: reloadTintColor, isCircle: false))
            .help("向当前 Metro 发送 Reload")

            Button {
                monitor.triggerDevMenu()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11.5, weight: .medium))
                    Text("Menu")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
            }
            .modifier(GlassCapsuleActionModifier(prominent: false, tint: nil, isCircle: false))
            .help("打开客户端 Dev Menu")

            Button {
                monitor.triggerDevTools()
            } label: {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 6)
                    .frame(height: 28)
            }
            .modifier(GlassCapsuleActionModifier(prominent: false, tint: nil, isCircle: false))
            .help("打开 React Native DevTools（需要 RN 0.73+）")
        }
    }

    @ViewBuilder
    private var reloadLeadingIcon: some View {
        switch monitor.actionResult {
        case .working:
            ProgressView()
                .controlSize(.mini)
                .tint(.white)
        case .success:
            Image(systemName: "checkmark")
                .font(.system(size: 11.5, weight: .bold))
        case .failure:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
        case .idle:
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 12, weight: .semibold))
        }
    }

    private var reloadButtonTitle: String {
        switch monitor.actionResult {
        case .idle:
            return "Reload"
        case .working:
            return "Reloading"
        case .success(let message):
            return message
        case .failure(let message):
            return message
        }
    }

    private var reloadTintColor: Color {
        switch monitor.actionResult {
        case .success:
            return .green
        case .failure:
            return .orange
        case .idle, .working:
            return monitor.activeInstance.isRunning ? .accentColor : .gray
        }
    }
}

final class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
    }

    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = MetroMonitor()
    private var panel: FloatingPanel?
    private var glassEffectBackdropView: NSView?
    private var statusItem: NSStatusItem?
    private var toggleOverlayMenuItem: NSMenuItem?
    private let positionXKey = "MetroReloader.windowX"
    private let positionYKey = "MetroReloader.windowY"
    private static let reopenNotificationName = Notification.Name("com.ym.MetroReloader.reopenOverlay")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let bundleIdentifier = Bundle.main.bundleIdentifier {
            let existingInstances = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .filter { $0 != NSRunningApplication.current }
            if !existingInstances.isEmpty {
                DistributedNotificationCenter.default().postNotificationName(
                    Self.reopenNotificationName,
                    object: nil,
                    userInfo: nil,
                    deliverImmediately: true
                )
                NSApp.terminate(nil)
                return
            }
        }

        NSApp.setActivationPolicy(.accessory)
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleExternalReopen),
            name: Self.reopenNotificationName,
            object: nil
        )
        setupStatusItem()
        setupFloatingPanel()
        monitor.startMonitoring()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showFloatingPanel()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        monitor.stopMonitoring()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "arrow.clockwise.circle.fill", accessibilityDescription: "Metro Reloader")
        }

        let menu = NSMenu()
        menu.delegate = self
        let reloadItem = NSMenuItem(title: "Reload 当前 Metro", action: #selector(handleMenuReload), keyEquivalent: "r")
        reloadItem.target = self
        menu.addItem(reloadItem)

        let devMenuItem = NSMenuItem(title: "打开 Dev Menu", action: #selector(handleMenuDevMenu), keyEquivalent: "d")
        devMenuItem.target = self
        menu.addItem(devMenuItem)

        let devToolsItem = NSMenuItem(title: "打开 DevTools", action: #selector(handleMenuDevTools), keyEquivalent: "j")
        devToolsItem.target = self
        menu.addItem(devToolsItem)

        menu.addItem(.separator())

        let toggleItem = NSMenuItem(title: "显示 / 隐藏悬浮框", action: #selector(handleToggleOverlay), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        toggleOverlayMenuItem = toggleItem

        let portItem = NSMenuItem(title: "添加自定义端口...", action: #selector(handlePromptCustomPort), keyEquivalent: "")
        portItem.target = self
        menu.addItem(portItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 MetroReloader", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        let isVisible = panel?.isVisible ?? false
        toggleOverlayMenuItem?.title = isVisible ? "隐藏悬浮框" : "显示悬浮框"
    }

    private func setupFloatingPanel() {
        let initialFrame = loadSavedOrigin()
        let floatingPanel = FloatingPanel(contentRect: initialFrame)

        let rootView = FloatingOverlayView(
            monitor: monitor,
            onGlassModeChanged: { [weak self] mode in
                self?.applyGlassMode(mode)
            },
            onHideToMenuBar: { [weak self] in
                self?.panel?.orderOut(nil)
            },
            onPromptCustomPort: { [weak self] in
                self?.promptCustomPort()
            }
        )
        let hostingView = NSHostingView(rootView: rootView)
        let targetSize = hostingView.fittingSize

        #if LIQUID_GLASS_SDK
        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView()
            glassView.cornerRadius = 20
            glassView.style = monitor.glassMode == .regular ? .regular : .clear
            if #available(macOS 27.0, *) {
                glassView.effectIsInteractive = true
            }
            hostingView.frame = NSRect(origin: .zero, size: targetSize)
            hostingView.autoresizingMask = [.width, .height]
            glassView.contentView = hostingView
            floatingPanel.contentView = glassView
            glassEffectBackdropView = glassView
        } else {
            floatingPanel.contentView = makeFallbackVisualEffectView(wrapping: hostingView)
        }
        #else
        floatingPanel.contentView = makeFallbackVisualEffectView(wrapping: hostingView)
        #endif

        floatingPanel.setContentSize(targetSize)
        ensureFrameVisible(for: floatingPanel)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePanelMoved),
            name: NSWindow.didMoveNotification,
            object: floatingPanel
        )

        floatingPanel.orderFrontRegardless()
        panel = floatingPanel
    }

    private func showFloatingPanel() {
        guard let panel else { return }
        ensureFrameVisible(for: panel)
        panel.orderFrontRegardless()
    }

    private func ensureFrameVisible(for targetPanel: NSPanel) {
        let frame = targetPanel.frame
        let isOnAnyScreen = NSScreen.screens.contains { screen in
            screen.visibleFrame.intersects(frame)
        }
        guard !isOnAnyScreen, let visibleFrame = NSScreen.main?.visibleFrame else { return }
        let newOrigin = NSPoint(
            x: visibleFrame.maxX - frame.width - 24,
            y: visibleFrame.maxY - frame.height - 24
        )
        targetPanel.setFrameOrigin(newOrigin)
    }

    private func makeFallbackVisualEffectView(wrapping hostingView: NSView) -> NSVisualEffectView {
        let visualEffect = NSVisualEffectView()
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 20
        visualEffect.layer?.masksToBounds = true
        visualEffect.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor)
        ])
        return visualEffect
    }

    private func applyGlassMode(_ mode: GlassAppearanceMode) {
        #if LIQUID_GLASS_SDK
        if #available(macOS 26.0, *),
           let glassView = glassEffectBackdropView as? NSGlassEffectView {
            glassView.style = mode == .regular ? .regular : .clear
        }
        #endif
    }

    private func loadSavedOrigin() -> NSRect {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: positionXKey) != nil,
           defaults.object(forKey: positionYKey) != nil {
            let originX = defaults.double(forKey: positionXKey)
            let originY = defaults.double(forKey: positionYKey)
            return NSRect(x: originX, y: originY, width: 276, height: 84)
        }

        if let visibleFrame = NSScreen.main?.visibleFrame {
            return NSRect(
                x: visibleFrame.maxX - 292,
                y: visibleFrame.maxY - 140,
                width: 276,
                height: 84
            )
        }
        return NSRect(x: 200, y: 200, width: 276, height: 84)
    }

    @objc private func handlePanelMoved() {
        guard let frame = panel?.frame else { return }
        UserDefaults.standard.set(frame.origin.x, forKey: positionXKey)
        UserDefaults.standard.set(frame.origin.y, forKey: positionYKey)
    }

    @objc private func handleMenuReload() {
        monitor.triggerReload()
    }

    @objc private func handleMenuDevMenu() {
        monitor.triggerDevMenu()
    }

    @objc private func handleMenuDevTools() {
        monitor.triggerDevTools()
    }

    @objc private func handleToggleOverlay() {
        guard let panel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            showFloatingPanel()
        }
    }

    @objc private func handleExternalReopen() {
        showFloatingPanel()
    }

    @objc private func handlePromptCustomPort() {
        promptCustomPort()
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }

    private func promptCustomPort() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "添加 Metro 端口"
        alert.informativeText = "请输入 Metro 服务监听的端口号（例如 8081、8082）："
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 180, height: 24))
        input.stringValue = "8081"
        alert.accessoryView = input

        let response = alert.runModal()
        if response == .alertFirstButtonReturn,
           let port = Int(input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
           (1...65535).contains(port) {
            monitor.addCustomPort(port)
        }
    }
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = AppDelegate()
    application.delegate = appDelegate
    application.run()
}
