import Foundation

@objc public protocol MonikerHelperProtocol {
    func handle(_ requestData: Data) throws -> Data
}
