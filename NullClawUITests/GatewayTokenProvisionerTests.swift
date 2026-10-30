#if os(macOS)
    @testable import NullClawUIMac
#else
    @testable import NullClawUI
#endif
import XCTest

/// Tests for manually provisioning a gateway token: verify against the
/// instance with a harmless probe, then store in the Keychain only on success.
/// Covers remote gateways where /pair is loopback-only, so the app can never
/// pair directly and tokens must be provisioned on the box.
final class GatewayTokenProvisionerTests: XCTestCase {
    private var mockConfig: URLSessionConfiguration!
    private let gatewayURL = URL(string: "http://radxa:5111")!
    private var token: String!

    override func setUp() async throws {
        try await super.setUp()
        MockURLProtocol.setup()
        mockConfig = URLSessionConfiguration.ephemeral
        mockConfig.protocolClasses = [MockURLProtocol.self]
        token = String(repeating: "a", count: 32)
    }

    override func tearDown() async throws {
        MockURLProtocol.tearDown()
        KeychainService.deleteToken(for: gatewayURL.absoluteString)
        mockConfig = nil
        token = nil
        try await super.tearDown()
    }

    func testProvisionStoresVerifiedToken() async throws {
        MockURLProtocol.handle(path: "/a2a") { [url = gatewayURL] _ in
            // Auth passed; the unknown probe method yields a JSON-RPC error body.
            let data = Data(
                "{\"jsonrpc\":\"2.0\",\"id\":\"p\",\"error\":{\"code\":-32601,\"message\":\"method not found\"}}"
                    .utf8
            )
            return (data, TestFixtures.httpResponse(for: url), nil)
        }

        try await GatewayTokenProvisioner.provision(token: token, for: gatewayURL, mockSessionConfig: mockConfig)

        let stored = try KeychainService.retrieveToken(for: gatewayURL.absoluteString)
        XCTAssertEqual(stored, token, "a verified token must be stored for the gateway URL")
    }

    func testProvisionThrowsAndStoresNothingWhenGatewayRejectsToken() async throws {
        MockURLProtocol.handle(path: "/a2a") { [url = gatewayURL] _ in
            (Data("{}".utf8), TestFixtures.unauthorizedResponse(url: url), nil)
        }

        do {
            try await GatewayTokenProvisioner.provision(token: token, for: gatewayURL, mockSessionConfig: mockConfig)
            XCTFail("a rejected token must throw")
        } catch GatewayError.tokenRejected {
            // expected — the provisioner normalizes verify failures
        }

        let stored = try KeychainService.retrieveToken(for: gatewayURL.absoluteString)
        XCTAssertNil(stored, "a rejected token must not be stored")
    }

    func testProvisionRejectsBlankTokenWithoutNetworkCall() async {
        MockURLProtocol.handle(path: "/a2a") { _ in
            XCTFail("blank tokens must not hit the network")
            return (nil, URLResponse(), nil)
        }

        do {
            try await GatewayTokenProvisioner.provision(token: "   ", for: gatewayURL, mockSessionConfig: mockConfig)
            XCTFail("a blank token must throw")
        } catch let GatewayError.tokenRejected {
            // expected
        } catch {
            XCTFail("unexpected error: \(error)")
        }

        let stored = try? KeychainService.retrieveToken(for: gatewayURL.absoluteString)
        XCTAssertNil(stored)
    }
}
