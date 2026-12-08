import AjarCore
import AppKit
import Security

enum HelperError: Error {
    case cancelled
    case failed(String)
}

/// Talks to the root helper and installs it on first use.
@MainActor
final class HelperClient {
    var onLost: (() -> Void)?
    private var connection: NSXPCConnection?
    private var generation = 0

    /// Asks for the administrator password only when the helper is missing, outdated or rejects this build.
    func ensureInstalled(prompt: String) async throws {
        if await version() == HelperInfo.version { return }
        dropConnection()
        guard let requirement = Self.ownRequirement(), let resources = Bundle.main.resourcePath else {
            throw HelperError.failed("The app is not signed")
        }
        let helper = Bundle.main.bundlePath + "/Contents/Helpers/AjarHelper"
        let plist = "\(resources)/\(HelperInfo.label).plist"
        try runAsRoot(script: "install-helper.sh", arguments: [helper, plist, requirement], prompt: prompt)
        for _ in 0..<20 {
            if await version() == HelperInfo.version { return }
            dropConnection()
            try? await Task.sleep(for: .milliseconds(500))
        }
        throw HelperError.failed("The helper does not respond")
    }

    func uninstall(prompt: String) throws {
        dropConnection()
        try runAsRoot(script: "uninstall-helper.sh", arguments: [], prompt: prompt)
    }

    func setActive(_ active: Bool) async throws {
        let error: String? = await call(fallback: "The helper is unavailable") { $0.setActive(active, reply: $1) }
        if let error { throw HelperError.failed(error) }
    }

    func renew() async -> Bool {
        await call(fallback: false) { $0.renew(reply: $1) }
    }

    private func version() async -> Int {
        await call(fallback: 0) { $0.version(reply: $1) }
    }

    private func call<T: Sendable>(
        fallback: T, _ body: (AjarHelperProtocol, @escaping (T) -> Void) -> Void
    ) async -> T {
        let connection = currentConnection()
        return await withCheckedContinuation { continuation in
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in continuation.resume(returning: fallback) }
            guard let helper = proxy as? AjarHelperProtocol else { return continuation.resume(returning: fallback) }
            body(helper) { continuation.resume(returning: $0) }
        }
    }

    private func currentConnection() -> NSXPCConnection {
        if let connection { return connection }
        let new = NSXPCConnection(machServiceName: HelperInfo.label, options: .privileged)
        new.remoteObjectInterface = NSXPCInterface(with: AjarHelperProtocol.self)
        generation += 1
        let lost: @Sendable () -> Void = { [weak self, generation] in
            Task { @MainActor in
                guard let self, self.connection != nil, self.generation == generation else { return }
                self.dropConnection()
                self.onLost?()
            }
        }
        new.interruptionHandler = lost
        new.invalidationHandler = lost
        new.resume()
        connection = new
        return new
    }

    private func dropConnection() {
        let old = connection
        connection = nil
        old?.invalidate()
    }

    private func runAsRoot(script: String, arguments: [String], prompt: String) throws {
        guard let path = Bundle.main.path(forResource: script, ofType: nil) else {
            throw HelperError.failed("\(script) is missing")
        }
        let command = (["/bin/sh", path] + arguments).map(Quoting.shell).joined(separator: " ")
        let source = "do shell script \(Quoting.appleScript(command)) with prompt \(Quoting.appleScript(prompt))"
            + " with administrator privileges"
        var error: NSDictionary?
        NSApp?.activate(ignoringOtherApps: true)
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return }
        if error[NSAppleScript.errorNumber] as? Int == -128 { throw HelperError.cancelled }
        throw HelperError.failed(error[NSAppleScript.errorMessage] as? String ?? "\(script) failed")
    }

    /// Code requirement that identifies this build; the helper accepts connections only from code that satisfies it.
    private static func ownRequirement() -> String? {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        var text: CFString?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess
        else { return nil }
        return text as String?
    }
}
