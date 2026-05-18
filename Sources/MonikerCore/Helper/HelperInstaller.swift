import Foundation
import ServiceManagement

public enum HelperInstaller {
    public static let serviceName = "com.moniker.helper"

    public enum InstallerError: Error {
        case installationFailed(OSStatus)
        case removalFailed(OSStatus)
    }

    public static func ensureInstalled() throws {
        var error: Unmanaged<CFError>?
        if SMJobBless(kSMDomainSystemLaunchd, serviceName as CFString, nil, &error) {
            return
        }

        if let error {
            throw error.takeRetainedValue()
        }

        throw InstallerError.installationFailed(-1)
    }

    public static func removeInstalledHelper() throws {
        var error: Unmanaged<CFError>?
        if SMJobRemove(kSMDomainSystemLaunchd, serviceName as CFString, nil, false, &error) {
            return
        }

        if let error {
            throw error.takeRetainedValue()
        }

        throw InstallerError.removalFailed(-1)
    }
}
