import Network
import XCTest
@testable import UsageCore

/// A server on this Mac only, answering every request with a redirect and recording what
/// was asked for. No network is involved.
private final class RedirectingServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "redirect-test")
    private var seen: [String] = []

    init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: params)
    }

    /// The request lines received so far.
    var requests: [String] { queue.sync { seen } }

    func start() throws -> Int {
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        listener.newConnectionHandler = { [weak self] c in
            guard let self else { return }
            c.start(queue: queue)
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                let line = String(decoding: data ?? Data(), as: UTF8.self).prefix { $0 != "\r" && $0 != "\r\n" }
                self.seen.append(String(line))
                let port = self.listener.port?.rawValue ?? 0
                let reply = "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:\(port)/elsewhere\r\n" +
                    "Content-Length: 0\r\nConnection: close\r\n\r\n"
                c.send(content: Data(reply.utf8), completion: .contentProcessed { _ in c.cancel() })
            }
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            throw URLError(.cannotConnectToHost)
        }
        return Int(port.rawValue)
    }

    func stop() { listener.cancel() }
}

final class RedirectTests: XCTestCase {
    func testTheUsageSessionNeverFollowsARedirect() async throws {
        let server = try RedirectingServer()
        let port = try server.start()
        defer { server.stop() }
        var req = URLRequest(url: try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/usage")))
        req.setValue("Bearer fake-test-token", forHTTPHeaderField: "Authorization")
        let session = UsageAPI.makeSession()
        defer { session.invalidateAndCancel() }
        let (_, response) = try await session.data(for: req)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 302) // the 3xx is the answer
        XCTAssertEqual(server.requests, ["GET /usage HTTP/1.1"])        // and nothing else was asked
    }
}
