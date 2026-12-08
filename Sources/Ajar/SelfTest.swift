import AjarCore
import Foundation

/// `Ajar --self-test`: switches the mode on and off through the real helper and checks the kernel flag.
/// Installs the helper (one password prompt) when needed. Exit status 0 means success.
enum SelfTest {
    static func run() -> Never {
        Task { @MainActor in
            do {
                guard !SystemPower.sleepDisabled else {
                    throw HelperError.failed("Sleep is already disabled; turn the mode off first")
                }
                let client = HelperClient()
                try await client.ensureInstalled(prompt: Preferences().text("helper.installPrompt"))
                print("helper: ok")
                try await client.setActive(true)
                try check("on", SystemPower.sleepDisabled)
                try check("lease", await client.renew())
                try await client.setActive(false)
                try check("off", !SystemPower.sleepDisabled)
                exit(0)
            } catch {
                print("failed: \(error)")
                exit(1)
            }
        }
        // NSAppleScript needs a running main run loop.
        while true { RunLoop.main.run(mode: .default, before: .distantFuture) }
    }

    private static func check(_ name: String, _ passed: Bool) throws {
        guard passed else { throw HelperError.failed(name) }
        print("\(name): ok")
    }
}
