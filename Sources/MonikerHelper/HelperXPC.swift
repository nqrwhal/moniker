import Foundation
import MonikerCore

final class HelperXPC: NSObject, NSXPCListenerDelegate, MonikerHelperProtocol {
    private let helper: MonikerHelper
    private lazy var listener = NSXPCListener(machServiceName: HelperInstaller.serviceName)

    init(helper: MonikerHelper = MonikerHelper()) {
        self.helper = helper
    }

    func resume() {
        listener.delegate = self
        listener.resume()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        newConnection.exportedInterface = NSXPCInterface(with: MonikerHelperProtocol.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    func handle(_ requestData: Data) throws -> Data {
        let request = try JSONDecoder.monikerHelper.decode(HelperRequest.self, from: requestData)
        let response = try helper.handle(request)
        return try JSONEncoder.monikerHelper.encode(response)
    }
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
