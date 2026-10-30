#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Unit tests for `InstanceGatewayClient` using `MockURLProtocol`.
final class InstanceGatewayClientTests: XCTestCase {
    private var client: InstanceGatewayClient!
    private var mockConfig: URLSessionConfiguration!

    override func setUp() async throws {
        try await super.setUp()
        MockURLProtocol.setup()
        mockConfig = URLSessionConfiguration.ephemeral
        mockConfig.protocolClasses = [MockURLProtocol.self]

        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        client = InstanceGatewayClient(baseURL: url, requiresPairing: false, mockSessionConfig: mockConfig)
    }

    override func tearDown() async throws {
        MockURLProtocol.tearDown()
        client = nil
        mockConfig = nil
        try await super.tearDown()
    }

    func testHealthCheckSuccess() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/health") { _ in
            let data = TestFixtures.healthResponseData
            let response = TestFixtures.healthResponse(url: url)
            return (data, response, nil)
        }

        try await client.checkHealth()
        // No error thrown means success
    }

    func testHealthCheckFailure() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/health") { _ in
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url,
                statusCode: 500,
                httpVersion: "HTTP/1.1",
                headerFields: [:]
            ))
            return (nil, response, nil)
        }

        do {
            try await client.checkHealth()
            XCTFail("Expected health check to throw")
        } catch {
            // Expected
            XCTAssertTrue(error is GatewayError)
        }
    }

    func testFetchAgentCardSuccess() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/.well-known/agent-card.json") { _ in
            let data = TestFixtures.agentCardData
            let response = TestFixtures.httpResponse(for: url)
            return (data, response, nil)
        }
        let card = try await client.fetchAgentCard()
        XCTAssertEqual(card.name, "TestAgent")
        XCTAssertEqual(card.version, "1.0.0")
        XCTAssertEqual(card.capabilities?.streaming, true)
    }

    func testFetchAgentCardNotFound() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/.well-known/agent-card.json") { _ in
            let response = try XCTUnwrap(HTTPURLResponse(
                url: url,
                statusCode: 404,
                httpVersion: "HTTP/1.1",
                headerFields: [:]
            ))
            return (nil, response, nil)
        }
        do {
            _ = try await client.fetchAgentCard()
            XCTFail("Expected fetchAgentCard to throw")
        } catch {
            XCTAssertTrue(error is GatewayError)
        }
    }

    func testPairingRequired() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/pair") { _ in
            // Gateway requires pairing → returns 200 with token
            let data = TestFixtures.pairingResponseData
            let response = TestFixtures.httpResponse(for: url)
            return (data, response, nil)
        }
        let token = try await client.pair(code: "123456")
        XCTAssertEqual(token, "test-bearer-token-abc123")
    }

    func testPairingNotRequired() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        MockURLProtocol.handle(path: "/pair") { _ in
            // Gateway returns 403 "pairing disabled" → open gateway
            let data = Data("{\"error\":\"pairing disabled\"}".utf8)
            let response = TestFixtures.pairingNotRequiredResponse(url: url)
            return (data, response, nil)
        }

        let token = try await client.pair(code: "")
        XCTAssertEqual(token, "")
        let mode = await client.pairingMode
        XCTAssertEqual(mode, .notRequired)
    }

    /// Regression: production gateways answer 403 "pairing requires loopback
    /// client on public bind" — they are NOT open. Treating every 403 as an
    /// open gateway flipped the client to tokenless mode and every later
    /// /a2a call then failed with 401.
    func testPairingLoopbackRestricted403DoesNotOpenGateway() async throws {
        let url = try XCTUnwrap(URL(string: "http://radxa:5111"))
        let pairedClient = InstanceGatewayClient(baseURL: url, requiresPairing: true, mockSessionConfig: mockConfig)
        MockURLProtocol.handle(path: "/pair") { _ in
            let data = Data("{\"error\":\"pairing requires loopback client on public bind\"}".utf8)
            let response = TestFixtures.pairingNotRequiredResponse(url: url)
            return (data, response, nil)
        }

        do {
            _ = try await pairedClient.pair(code: "")
            XCTFail("loopback-restricted 403 must not be treated as an open gateway")
        } catch let GatewayError.httpError(code) {
            XCTAssertEqual(code, 403)
        }
        let mode = await pairedClient.pairingMode
        XCTAssertEqual(mode, .required, "a loopback-restricted 403 must not flip the client to tokenless mode")
    }

    func testVerifyBearerTokenAcceptedOnJSONRPCErrorBody() async throws {
        // Auth failure short-circuits before method dispatch, so a 200 with a
        // JSON-RPC "method not found" error proves the bearer was accepted.
        MockURLProtocol.handle(path: "/a2a") { [url = URL(string: "http://localhost:5111")!] _ in
            let data = Data(
                "{\"jsonrpc\":\"2.0\",\"id\":\"p\",\"error\":{\"code\":-32601,\"message\":\"method not found\"}}"
                    .utf8
            )
            return (data, TestFixtures.httpResponse(for: url), nil)
        }
        await client.setToken("some-token")
        try await client.verifyBearerToken()
    }

    func testVerifyBearerTokenThrowsOn401() async throws {
        MockURLProtocol.handle(path: "/a2a") { [url = URL(string: "http://localhost:5111")!] _ in
            (Data("{\"error\":\"unauthorized\"}".utf8), TestFixtures.unauthorizedResponse(url: url), nil)
        }
        await client.setToken("wrong-token")
        do {
            try await client.verifyBearerToken()
            XCTFail("a 401 probe must throw")
        } catch let GatewayError.httpError(code) {
            XCTAssertEqual(code, 401)
        }
    }

    /// A bare 403 with no recognizable body must stay pairing-required —
    /// only an explicit "pairing disabled" opens the gateway.
    func testUnrecognized403BodyDoesNotOpenGateway() async throws {
        let url = try XCTUnwrap(URL(string: "http://localhost:5111"))
        let pairedClient = InstanceGatewayClient(baseURL: url, requiresPairing: true, mockSessionConfig: mockConfig)
        MockURLProtocol.handle(path: "/pair") { _ in
            let response = TestFixtures.pairingNotRequiredResponse(url: url)
            return (nil, response, nil)
        }

        do {
            _ = try await pairedClient.pair(code: "")
            XCTFail("unrecognized 403 must not be treated as an open gateway")
        } catch let GatewayError.httpError(code) {
            XCTAssertEqual(code, 403)
        }
        let mode = await pairedClient.pairingMode
        XCTAssertEqual(mode, .required, "only an explicit pairing-disabled 403 may open the gateway")
    }
}
