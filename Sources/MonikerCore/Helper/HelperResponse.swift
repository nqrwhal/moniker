import Foundation

public struct HelperResponse: Codable, Equatable, Sendable {
    public let success: Bool
    public let message: String?

    public init(success: Bool, message: String? = nil) {
        self.success = success
        self.message = message
    }

    public static func success(_ message: String? = nil) -> HelperResponse {
        HelperResponse(success: true, message: message)
    }

    public static func failure(_ message: String) -> HelperResponse {
        HelperResponse(success: false, message: message)
    }
}
