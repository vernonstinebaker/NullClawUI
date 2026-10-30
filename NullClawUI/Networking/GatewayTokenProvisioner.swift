import Foundation

/// Provisions a manually-supplied gateway token: verify it against the
/// instance with a harmless probe, then store it in the Keychain on success.
/// Covers remote gateways where `/pair` is loopback-only on public binds, so
/// the app can never pair directly and tokens must be provisioned on the box.
enum GatewayTokenProvisioner {
    static func provision(
        token: String,
        for url: URL,
        mockSessionConfig: URLSessionConfiguration? = nil
    ) async throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GatewayError.tokenRejected }

        let client = if let mockSessionConfig {
            InstanceGatewayClient(baseURL: url, requiresPairing: true, mockSessionConfig: mockSessionConfig)
        } else {
            InstanceGatewayClient(baseURL: url, requiresPairing: true)
        }
        await client.setToken(trimmed)
        do {
            try await client.verifyBearerToken()
        } catch {
            throw GatewayError.tokenRejected
        }
        try KeychainService.storeToken(trimmed, for: url.absoluteString)
    }
}
