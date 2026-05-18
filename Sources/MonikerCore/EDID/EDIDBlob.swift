import Foundation

public struct EDIDBlob: Equatable {
    public let data: Data

    public init(data: Data) {
        self.data = data
    }
}
