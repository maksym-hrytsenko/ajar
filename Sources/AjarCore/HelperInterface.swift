import Foundation

/// XPC interface of the root helper. Kept to the bare minimum: the helper can do nothing but flip one setting.
@objc public protocol AjarHelperProtocol {
    func version(reply: @escaping (Int) -> Void)
    /// Replies with nil on success or with a technical error description.
    func setActive(_ active: Bool, reply: @escaping (String?) -> Void)
    /// Replies false when the caller no longer holds the session.
    func renew(reply: @escaping (Bool) -> Void)
}

public enum HelperInfo {
    /// Bump on every change of the helper or its protocol; the app then offers to reinstall it.
    public static let version = 1
    public static let label = "com.maksymhrytsenko.ajar.helper"
    public static let requirementPath = "/Library/Application Support/Ajar/client-requirement"
    public static let leaseTimeToLive: TimeInterval = 60
}

public enum Quoting {
    public static func shell(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func appleScript(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
