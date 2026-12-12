import AppKit
import Foundation
import QwenBarCore

@main
@MainActor
final class QwenBarApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let statusDot = NSView()
    private let menu = NSMenu()

    private let qwenStatusItem = NSMenuItem(title: "Qwen: проверка…", action: nil, keyEquivalent: "")
    private let tunnelStatusItem = NSMenuItem(title: "Туннель: выключен", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "Включить", action: #selector(toggleService), keyEquivalent: "")
    private let upgradeItem = NSMenuItem(title: "Обновить Qwen", action: #selector(upgradeQwen), keyEquivalent: "")
    private let openWebItem = NSMenuItem(title: "Открыть Web UI", action: #selector(openWebUI), keyEquivalent: "")
    private let copyPhoneURLItem = NSMenuItem(title: "Скопировать ссылку для телефона", action: #selector(copyPhoneURL), keyEquivalent: "")
    private let authItem = NSMenuItem(title: "Войти в Qwen (/auth)", action: #selector(signInQwen), keyEquivalent: "")
    private let openConfigItem = NSMenuItem(title: "Открыть конфиг", action: #selector(openConfig), keyEquivalent: "")
    private let openLogItem = NSMenuItem(title: "Открыть лог", action: #selector(openLog), keyEquivalent: "")
    private let launchAtLoginItem = NSMenuItem(title: "Автозапуск при входе", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: "Выход", action: #selector(quitApp), keyEquivalent: "q")

    private var config = QwenBarConfig()
    private var desiredEnabled = false
    private var daemonRunning = false
    private var tunnelConnected = false
    private var upgrading = false
    private var authing = false
    private var lastError: String?
    private var qwenVersion: String?

    private var tunnelProcess: Process?
    private var tunnelRestartTask: Task<Void, Never>?
    private var authProcess: Process?
    private var pollTimer: Timer?

    private let launchAgentLabel = "io.github.oviron.qwen-bar"
    private let logURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/log/qwen-bar.log")
    }()

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(launchAgentLabel).plist")
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = QwenBarApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        loadConfig()
        setupStatusItem()
        setupMenu()
        log("QwenBar started")
        Task {
            await refreshState()
            if daemonRunning {
                desiredEnabled = true
                ensureTunnelIfNeeded()
            }
            updateUI()
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshState()
                self?.updateUI()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pollTimer?.invalidate()
        tunnelRestartTask?.cancel()
        stopTunnelProcess()
        if config.stopOnQuit && daemonRunning {
            let bin = findExecutable("qwen")
            if let bin {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: bin)
                proc.arguments = ["daemon", "stop", "--port", String(config.port)]
                proc.environment = processEnvironment()
                try? proc.run()
                proc.waitUntilExit()
            }
        }
        log("QwenBar terminated")
    }

    private func loadConfig() {
        do {
            try QwenBarConfig.saveDefaultIfMissing()
            config = try QwenBarConfig.load()
        } catch {
            log("Failed to load config: \(error.localizedDescription)")
            lastError = "Ошибка конфига"
        }
    }

    private func setupStatusItem() {
        if let button = statusItem.button {
            button.image = makeQwenMenuIcon()
            statusDot.frame = NSRect(x: button.bounds.midX + 5, y: 2, width: 5, height: 5)
            statusDot.wantsLayer = true
            statusDot.layer?.cornerRadius = 2.5
            statusDot.isHidden = true
            button.addSubview(statusDot)
        }
        statusItem.menu = menu
    }

    private func makeQwenMenuIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            let cx: CGFloat = 9
            let cy: CGFloat = 9
            let r: CGFloat = 7.4

            func triangle(startAngle: CGFloat) -> NSBezierPath {
                let path = NSBezierPath()
                for i in 0..<3 {
                    let angle = startAngle + CGFloat(i) * (2.0 * .pi / 3.0)
                    let pt = NSPoint(x: cx + r * cos(angle), y: cy + r * sin(angle))
                    if i == 0 {
                        path.move(to: pt)
                    } else {
                        path.line(to: pt)
                    }
                }
                path.close()
                path.lineWidth = 1.55
                path.lineJoinStyle = .round
                path.lineCapStyle = .round
                return path
            }

            // Two interlocking triangles + inner hexagon accent matching Qwen's 6-point knot.
            triangle(startAngle: .pi / 2).stroke()
            triangle(startAngle: -.pi / 2).stroke()

            let inner = NSBezierPath()
            let ir: CGFloat = 2.6
            for i in 0..<6 {
                let angle = CGFloat(i) * (.pi / 3.0)
                let pt = NSPoint(x: cx + ir * cos(angle), y: cy + ir * sin(angle))
                if i == 0 { inner.move(to: pt) } else { inner.line(to: pt) }
            }
            inner.close()
            inner.lineWidth = 1.1
            inner.lineJoinStyle = .round
            inner.stroke()

            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "QwenBar"
        return image
    }

    private func setupMenu() {
        menu.delegate = self
        qwenStatusItem.isEnabled = false
        tunnelStatusItem.isEnabled = false

        for item in [toggleItem, upgradeItem, openWebItem, copyPhoneURLItem, authItem, openConfigItem, openLogItem, launchAtLoginItem, quitItem] {
            item.target = self
        }

        menu.addItem(qwenStatusItem)
        menu.addItem(tunnelStatusItem)
        menu.addItem(.separator())
        menu.addItem(toggleItem)
        menu.addItem(upgradeItem)
        menu.addItem(.separator())
        menu.addItem(openWebItem)
        menu.addItem(copyPhoneURLItem)
        menu.addItem(authItem)
        menu.addItem(.separator())
        menu.addItem(openConfigItem)
        menu.addItem(openLogItem)
        menu.addItem(launchAtLoginItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)
    }

    func menuWillOpen(_ menu: NSMenu) {
        loadConfig()
        Task {
            await refreshState()
            updateUI()
        }
    }

    private func updateUI() {
        let verSuffix = qwenVersion.map { " (\($0))" } ?? ""
        if upgrading {
            qwenStatusItem.title = "Qwen: обновляется…\(verSuffix)"
        } else if daemonRunning {
            qwenStatusItem.title = "Qwen: работает\(verSuffix)"
        } else if let lastError {
            qwenStatusItem.title = "Qwen: \(lastError)\(verSuffix)"
        } else {
            qwenStatusItem.title = "Qwen: выключен\(verSuffix)"
        }

        if !config.tunnel.enabled {
            tunnelStatusItem.title = "Туннель: отключён в конфиге"
        } else if tunnelConnected {
            tunnelStatusItem.title = "Туннель: подключён (\(config.tunnel.sshHost))"
        } else if desiredEnabled {
            tunnelStatusItem.title = "Туннель: переподключение…"
        } else {
            tunnelStatusItem.title = "Туннель: выключен"
        }

        toggleItem.title = desiredEnabled ? "Выключить" : "Включить"
        toggleItem.isEnabled = !upgrading
        upgradeItem.isEnabled = !upgrading
        authItem.isEnabled = !authing
        authItem.title = authing ? "Войти в Qwen (ждём подтверждения…)" : "Войти в Qwen (/auth)"
        openWebItem.isEnabled = daemonRunning
        launchAtLoginItem.state = FileManager.default.fileExists(atPath: launchAgentURL.path) ? .on : .off

        if upgrading || (desiredEnabled && (!daemonRunning || (config.tunnel.enabled && !tunnelConnected))) {
            statusDot.isHidden = false
            statusDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        } else if daemonRunning && (!config.tunnel.enabled || tunnelConnected) {
            statusDot.isHidden = false
            statusDot.layer?.backgroundColor = NSColor.systemGreen.cgColor
        } else if lastError != nil {
            statusDot.isHidden = false
            statusDot.layer?.backgroundColor = NSColor.systemRed.cgColor
        } else {
            statusDot.isHidden = true
        }
    }

    @objc private func toggleService() {
        if desiredEnabled {
            Task { await stopAll() }
        } else {
            Task { await startAll() }
        }
    }

    private func startAll() async {
        loadConfig()
        desiredEnabled = true
        lastError = nil
        updateUI()

        guard let qwenBin = findExecutable("qwen") else {
            lastError = "qwen не найден"
            desiredEnabled = false
            updateUI()
            return
        }

        _ = await runCommand(qwenBin, args: ["daemon", "stop", "--port", String(config.port)])
        var env = processEnvironment()
        if let token = readRemoteToken() {
            env["QWEN_SERVER_TOKEN"] = token
        }

        let startRes = await runCommand(qwenBin, args: QwenBarHelpers.daemonStartArguments(config: config), extraEnv: env)
        if startRes.code != 0 {
            log("qwen daemon start failed (code \(startRes.code)): \(startRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
            lastError = "ошибка запуска"
            desiredEnabled = false
            await refreshState()
            updateUI()
            return
        }

        log("qwen daemon started on \(config.bindHost):\(config.port)")
        await refreshState()
        ensureTunnelIfNeeded()
        updateUI()
    }

    private func stopAll() async {
        desiredEnabled = false
        lastError = nil
        tunnelRestartTask?.cancel()
        tunnelRestartTask = nil
        stopTunnelProcess()

        if let qwenBin = findExecutable("qwen") {
            let res = await runCommand(qwenBin, args: ["daemon", "stop", "--port", String(config.port)])
            log("qwen daemon stop exit=\(res.code)")
        }
        await refreshState()
        updateUI()
    }

    @objc private func upgradeQwen() {
        guard !upgrading else { return }
        Task {
            upgrading = true
            lastError = nil
            let wasEnabled = desiredEnabled || daemonRunning
            updateUI()

            guard let brewBin = findExecutable("brew") else {
                lastError = "brew не найден"
                upgrading = false
                updateUI()
                return
            }

            if wasEnabled, let qwenBin = findExecutable("qwen") {
                _ = await runCommand(qwenBin, args: ["daemon", "stop", "--port", String(config.port)])
            }

            log("Running brew upgrade qwen-code")
            let res = await runCommand(brewBin, args: ["upgrade", "qwen-code"])
            log("brew upgrade exit=\(res.code)")
            if res.code != 0 {
                lastError = "ошибка обновления"
            }

            qwenVersion = nil
            upgrading = false
            await refreshState()
            if wasEnabled {
                await startAll()
            } else {
                updateUI()
            }
        }
    }

    @objc private func openWebUI() {
        loadConfig()
        let token = readRemoteToken()
        guard let url = QwenBarHelpers.localWebURL(config: config, token: token) else { return }
        if let appName = config.browserApp, !appName.isEmpty {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            proc.arguments = ["-a", appName, url.absoluteString]
            try? proc.run()
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func copyPhoneURL() {
        loadConfig()
        let path = QwenBarHelpers.expandTilde(config.remoteUrlFile)
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty
        else {
            lastError = "нет remote-url.txt"
            updateUI()
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(raw, forType: .string)
    }

    @objc private func signInQwen() {
        guard !authing else { return }
        guard let nodeBin = findExecutable("node"), let qwenBin = findExecutable("qwen") else {
            lastError = "node/qwen не найден"
            updateUI()
            return
        }

        authing = true
        lastError = nil
        updateUI()

        let resolvedQwen = URL(fileURLWithPath: qwenBin).resolvingSymlinksInPath()
        let chunksDir = resolvedQwen.deletingLastPathComponent().appendingPathComponent("chunks").path

        let script = """
        import fs from "node:fs";
        import path from "node:path";
        const dir = process.argv[1];
        const files = fs.readdirSync(dir).filter((f) => f.endsWith(".js"));
        let sessFile = null;
        let urlFile = null;
        for (const f of files) {
          const content = fs.readFileSync(path.join(dir, f), "utf8");
          if (!sessFile && content.includes("QwenSubscriptionSession")) sessFile = path.join(dir, f);
          if (!urlFile && content.includes("getQwenSubscriptionAuthorizationUrl")) urlFile = path.join(dir, f);
          if (sessFile && urlFile) break;
        }
        if (!sessFile || !urlFile) throw new Error("Qwen auth chunks not found");
        const { QwenSubscriptionSession } = await import(sessFile);
        const { getQwenSubscriptionAuthorizationUrl } = await import(urlFile);
        const session = new QwenSubscriptionSession();
        const ac = new AbortController();
        const t = setTimeout(() => ac.abort(new Error("timeout")), 10 * 60 * 1000);
        try {
          await session.signIn((device) => {
            const authUrl = getQwenSubscriptionAuthorizationUrl(device.user_code, "cli");
            console.log("AUTH_URL=" + authUrl);
          }, ac.signal);
          console.log("SIGN_IN_OK");
        } finally {
          clearTimeout(t);
        }
        """

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: nodeBin)
        proc.arguments = ["--input-type=module", "-e", script, chunksDir]
        proc.environment = processEnvironment()

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        authProcess = proc

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            for line in chunk.components(separatedBy: .newlines) where line.hasPrefix("AUTH_URL=") {
                let authUrl = String(line.dropFirst("AUTH_URL=".count))
                Task { @MainActor [weak self] in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(authUrl, forType: .string)
                    if let url = URL(string: authUrl) {
                        if let appName = self?.config.browserApp, !appName.isEmpty {
                            let openProc = Process()
                            openProc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                            openProc.arguments = ["-a", appName, url.absoluteString]
                            try? openProc.run()
                        } else {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    self?.log("Opened Qwen OAuth authorize URL")
                }
            }
        }

        proc.terminationHandler = { [weak self] p in
            pipe.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.authProcess = nil
                self.authing = false
                if p.terminationStatus == 0 {
                    self.log("Qwen OAuth sign-in succeeded")
                } else {
                    self.log("Qwen OAuth sign-in exited with \(p.terminationStatus)")
                    self.lastError = "вход не завершён"
                }
                self.updateUI()
            }
        }

        do {
            try proc.run()
        } catch {
            authProcess = nil
            authing = false
            lastError = "ошибка /auth"
            updateUI()
        }
    }

    @objc private func openConfig() {
        try? QwenBarConfig.saveDefaultIfMissing()
        NSWorkspace.shared.open(QwenBarConfig.defaultConfigURL)
    }

    @objc private func openLog() {
        ensureLogDir()
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: Data())
        }
        NSWorkspace.shared.open(logURL)
    }

    @objc private func toggleLaunchAtLogin() {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentURL.path) {
            try? fm.removeItem(at: launchAgentURL)
            log("Removed launch agent")
        } else {
            let appExec = Bundle.main.executablePath ?? "/Applications/QwenBar.app/Contents/MacOS/QwenBar"
            let plist: [String: Any] = [
                "Label": launchAgentLabel,
                "ProgramArguments": [appExec],
                "RunAtLoad": true,
            ]
            do {
                try fm.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                try data.write(to: launchAgentURL, options: .atomic)
                log("Installed launch agent")
            } catch {
                log("Failed to write launch agent: \(error.localizedDescription)")
            }
        }
        updateUI()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func refreshState() async {
        if qwenVersion == nil, let qwenBin = findExecutable("qwen") {
            let res = await runCommand(qwenBin, args: ["--version"])
            if res.code == 0 {
                qwenVersion = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        daemonRunning = await probeDaemonHTTP()
        tunnelConnected = tunnelProcess?.isRunning == true
    }

    private func probeDaemonHTTP() async -> Bool {
        guard let url = URL(string: "http://\(config.bindHost):\(config.port)/") else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 1.5
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    private func ensureTunnelIfNeeded() {
        guard desiredEnabled, config.tunnel.enabled else { return }
        guard tunnelProcess?.isRunning != true, tunnelRestartTask == nil else { return }
        launchTunnelLoop()
    }

    private func launchTunnelLoop() {
        tunnelRestartTask?.cancel()
        tunnelRestartTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.desiredEnabled, self.config.tunnel.enabled {
                let exitCode = await self.runTunnelOnce()
                if Task.isCancelled || !self.desiredEnabled { break }
                self.log("SSH tunnel exited with code \(exitCode); retrying in 5s")
                self.updateUI()
                try? await Task.sleep(for: .seconds(5))
            }
            self?.tunnelRestartTask = nil
        }
    }

    private func runTunnelOnce() async -> Int32 {
        await withCheckedContinuation { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            proc.arguments = QwenBarHelpers.sshArguments(tunnel: config.tunnel)
            proc.environment = processEnvironment()

            let errPipe = Pipe()
            proc.standardError = errPipe
            proc.standardOutput = FileHandle.nullDevice

            proc.terminationHandler = { [weak self] finished in
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                Task { @MainActor [weak self] in
                    self?.tunnelProcess = nil
                    self?.tunnelConnected = false
                    if !errText.isEmpty {
                        self?.log("ssh stderr: \(errText)")
                    }
                    self?.updateUI()
                }
                continuation.resume(returning: finished.terminationStatus)
            }

            do {
                try proc.run()
                tunnelProcess = proc
                tunnelConnected = true
                log("SSH tunnel started to \(config.tunnel.sshHost)")
                updateUI()
            } catch {
                log("Failed to launch ssh: \(error.localizedDescription)")
                continuation.resume(returning: -1)
            }
        }
    }

    private func stopTunnelProcess() {
        tunnelProcess?.terminate()
        tunnelProcess = nil
        tunnelConnected = false
    }

    private func readRemoteToken() -> String? {
        let path = QwenBarHelpers.expandTilde(config.remoteUrlFile)
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        return QwenBarHelpers.extractBearerToken(fromRemoteUrl: raw)
    }

    private func findExecutable(_ name: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private func processEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = "\(extra):\(existing)"
        } else {
            env["PATH"] = extra
        }
        return env
    }

    private func runCommand(_ executable: String, args: [String], extraEnv: [String: String]? = nil) async -> (code: Int32, stdout: String, stderr: String) {
        await Task.detached {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: executable)
            proc.arguments = args
            proc.environment = extraEnv ?? [
                "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
                "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
                "LANG": "ru_RU.UTF-8",
            ]
            let outPipe = Pipe()
            let errPipe = Pipe()
            proc.standardOutput = outPipe
            proc.standardError = errPipe
            do {
                try proc.run()
                proc.waitUntilExit()
                let out = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return (proc.terminationStatus, out, err)
            } catch {
                return (-1, "", error.localizedDescription)
            }
        }.value
    }

    private func ensureLogDir() {
        try? FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    private func log(_ message: String) {
        ensureLogDir()
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(stamp)] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: logURL.path),
           let handle = try? FileHandle(forWritingTo: logURL)
        {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        } else {
            try? data.write(to: logURL, options: .atomic)
        }
    }
}
