import Foundation

public enum EDIDValidator {
    public static func validate(_ data: Data) -> Bool {
        guard data.count >= 128 else { return false }
        let base = Array(data.prefix(128))
        guard EDIDParser.hasValidHeader(Data(base)) else { return false }
        return base.reduce(0, { ($0 + Int($1)) & 0xFF }) == 0
    }
}
