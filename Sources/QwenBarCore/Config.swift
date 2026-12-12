import Foundation

public struct TunnelConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var sshHost: String
    public var sshPort: Int
    public var remoteBind: String
    public var localTarget: String

    public init(
        enabled: Bool = false,
        sshHost: String = "user@example.com",
        sshPort: Int = 22,
        remoteBind: String = "127.0.0.1:4170",
        localTarget: String = "127.0.0.1:4170"
    ) {
        self.enabled = enabled
        self.sshHost = sshHost
        self.sshPort = sshPort
        self.remoteBind = remoteBind
        self.localTarget = localTarget
    }
}

public struct QwenBarConfig: Codable, Sendable, Equatable {
    public var workspace: String
    public var bindHost: String
    public var port: Int
    public var remoteUrlFile: String
    public var browserApp: String?
    public var stopOnQuit: Bool
    public var tunnel: TunnelConfig

    public init(
        workspace: String = "~",
        bindHost: String = "127.0.0.1",
        port: Int = 4170,
        remoteUrlFile: String = "~/.qwen/remote-url.txt",
        browserApp: String? = nil,
        stopOnQuit: Bool = true,
        tunnel: TunnelConfig = TunnelConfig()
    ) {
        self.workspace = workspace
        self.bindHost = bindHost
        self.port = port
        self.remoteUrlFile = remoteUrlFile
        self.browserApp = browserApp
        self.stopOnQuit = stopOnQuit
        self.tunnel = tunnel
    }

    public static let defaultConfigURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/qwen-bar/config.json")
    }()

    public static func load(from url: URL = defaultConfigURL) throws -> QwenBarConfig {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(QwenBarConfig.self, from: data)
    }

    public static func saveDefaultIfMissing(to url: URL = defaultConfigURL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { return }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(QwenBarConfig())
        try data.write(to: url, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

public enum QwenBarHelpers {
    public static func expandTilde(_ path: String, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        if path == "~" {
            return homeDirectory.path
        }
        if path.hasPrefix("~/") {
            let suffix = String(path.dropFirst(2))
            return homeDirectory.appendingPathComponent(suffix).path
        }
        return path
    }

    public static func extractBearerToken(fromRemoteUrl rawUrl: String) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let fragment = components.fragment,
              !fragment.isEmpty
        else {
            return nil
        }

        var query = URLComponents()
        query.percentEncodedQuery = fragment
        guard let token = query.queryItems?.first(where: { $0.name == "token" })?.value,
              !token.isEmpty
        else {
            return nil
        }
        return token
    }

    public static func daemonStartArguments(config: QwenBarConfig) -> [String] {
        [
            "daemon", "start",
            "--hostname", config.bindHost,
            "--port", String(config.port),
            "--workspace", expandTilde(config.workspace),
            "--web",
            "--wait",
        ]
    }

    public static func sshArguments(tunnel: TunnelConfig) -> [String] {
        [
            "-N",
            "-o", "ExitOnForwardFailure=yes",
            "-o", "ServerAliveInterval=15",
            "-o", "ServerAliveCountMax=3",
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=10",
            "-p", String(tunnel.sshPort),
            "-R", "\(tunnel.remoteBind):\(tunnel.localTarget)",
            tunnel.sshHost,
        ]
    }

    public static func localWebURL(config: QwenBarConfig, token: String?) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = config.bindHost
        components.port = config.port
        components.path = "/"
        if let token, !token.isEmpty {
            var frag = URLComponents()
            frag.queryItems = [URLQueryItem(name: "token", value: token)]
            components.fragment = frag.percentEncodedQuery
        }
        return components.url
    }
}
