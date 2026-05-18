import Foundation
import MonikerCore

final class MonikerHelper {
    func handle(_ request: HelperRequest) throws -> HelperResponse {
        switch request.action {
        case .install:
            return .success("install request received for \(request.displayID)")
        case .remove:
            return .success("remove request received for \(request.displayID)")
        case .restore:
            return .success("restore request received for \(request.displayID)")
        }
    }
}
