import Foundation

public enum HelperClient {
    public protocol Transport {
        func send(_ requestData: Data) throws -> Data
    }

    public enum HelperClientError: Error {
        case invalidResponse
    }

    public static func send(_ request: HelperRequest, transport: Transport = XPCTransport()) throws -> HelperResponse {
        let data = try requestData(for: request)
        let responseData = try transport.send(data)
        return try response(from: responseData)
    }

    public static func requestData(for request: HelperRequest) throws -> Data {
        try JSONEncoder.monikerHelper.encode(request)
    }

    public static func response(from data: Data) throws -> HelperResponse {
        try JSONDecoder.monikerHelper.decode(HelperResponse.self, from: data)
    }
}

extension HelperClient {
    public struct XPCTransport: Transport {
        public init() {}

        public func send(_ requestData: Data) throws -> Data {
            let connection = NSXPCConnection(machServiceName: HelperInstaller.serviceName, options: .privileged)
            connection.remoteObjectInterface = NSXPCInterface(with: HelperXPCServiceProtocol.self)
            connection.resume()
            defer { connection.invalidate() }

            guard let proxy = connection.remoteObjectProxyWithErrorHandler({ error in
                _ = error
            }) as? HelperXPCServiceProtocol else {
                throw HelperClient.HelperClientError.invalidResponse
            }

            return try proxy.handle(requestData)
        }
    }
}

@objc
private protocol HelperXPCServiceProtocol {
    func handle(_ requestData: Data) throws -> Data
}

extension JSONEncoder {
    fileprivate static var monikerHelper: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    fileprivate static var monikerHelper: JSONDecoder {
        JSONDecoder()
    }
}
