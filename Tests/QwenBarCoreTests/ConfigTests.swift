import XCTest

@testable import QwenBarCore

final class ConfigTests: XCTestCase {
    func testDecodesConfigAndExpandsTilde() throws {
        let json = """
            {
              "workspace": "~/projects",
              "bindHost": "127.0.0.1",
              "port": 4170,
              "remoteUrlFile": "~/.qwen/remote-url.txt",
              "browserApp": "Safari",
              "stopOnQuit": false,
              "tunnel": {
                "enabled": true,
                "sshHost": "user@example.org",
                "sshPort": 2222,
                "remoteBind": "127.0.0.1:4170",
                "localTarget": "127.0.0.1:4170"
              }
            }
            """
        let config = try JSONDecoder().decode(QwenBarConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.workspace, "~/projects")
        XCTAssertEqual(config.browserApp, "Safari")
        XCTAssertFalse(config.stopOnQuit)
        XCTAssertTrue(config.tunnel.enabled)
        XCTAssertEqual(config.tunnel.sshPort, 2222)

        let fakeHome = URL(fileURLWithPath: "/Users/tester")
        XCTAssertEqual(
            QwenBarHelpers.expandTilde("~/projects", homeDirectory: fakeHome),
            "/Users/tester/projects"
        )
        XCTAssertEqual(
            QwenBarHelpers.expandTilde("~", homeDirectory: fakeHome),
            "/Users/tester"
        )
    }

    func testExtractsBearerTokenFromFragment() {
        let url = "https://example.com/unlock-abc123#token=mySecretToken_42"
        XCTAssertEqual(QwenBarHelpers.extractBearerToken(fromRemoteUrl: url), "mySecretToken_42")
        XCTAssertNil(QwenBarHelpers.extractBearerToken(fromRemoteUrl: "https://example.com/"))
        XCTAssertNil(QwenBarHelpers.extractBearerToken(fromRemoteUrl: "https://example.com/#foo=bar"))
        XCTAssertNil(QwenBarHelpers.extractBearerToken(fromRemoteUrl: "not a url"))
    }

    func testBuildsDaemonAndSSHArguments() {
        let config = QwenBarConfig(
            workspace: "/tmp/ws",
            bindHost: "127.0.0.1",
            port: 4170,
            tunnel: TunnelConfig(
                enabled: true,
                sshHost: "user@host.example",
                sshPort: 2222,
                remoteBind: "127.0.0.1:4170",
                localTarget: "127.0.0.1:4170"
            )
        )
        XCTAssertEqual(
            QwenBarHelpers.daemonStartArguments(config: config),
            ["daemon", "start", "--hostname", "127.0.0.1", "--port", "4170", "--workspace", "/tmp/ws", "--web", "--wait"]
        )
        XCTAssertEqual(
            QwenBarHelpers.sshArguments(tunnel: config.tunnel),
            [
                "-N",
                "-o", "ExitOnForwardFailure=yes",
                "-o", "ServerAliveInterval=15",
                "-o", "ServerAliveCountMax=3",
                "-o", "BatchMode=yes",
                "-o", "ConnectTimeout=10",
                "-p", "2222",
                "-R", "127.0.0.1:4170:127.0.0.1:4170",
                "user@host.example",
            ]
        )
    }

    func testBuildsLocalWebURLWithToken() {
        let config = QwenBarConfig(bindHost: "127.0.0.1", port: 4170)
        XCTAssertEqual(
            QwenBarHelpers.localWebURL(config: config, token: "abc")?.absoluteString,
            "http://127.0.0.1:4170/#token=abc"
        )
        XCTAssertEqual(
            QwenBarHelpers.localWebURL(config: config, token: nil)?.absoluteString,
            "http://127.0.0.1:4170/"
        )
    }
}
