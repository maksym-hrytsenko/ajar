import AjarCore
import Foundation
import Testing

private let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

@Suite struct ResourceTests {
    private func strings(_ language: String) throws -> [String: String] {
        let url = root.appendingPathComponent("Resources/\(language).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    @Test(arguments: ["uk", "ru"]) func localizationIsComplete(language: String) throws {
        let english = try strings("en")
        let other = try strings(language)
        #expect(Set(english.keys) == Set(other.keys))
        for (key, value) in english {
            #expect(value.components(separatedBy: "%").count == other[key]?.components(separatedBy: "%").count, "\(key)")
        }
    }

    @Test func everyStopReasonHasText() throws {
        let english = try strings("en")
        for reason in StopReason.allCases {
            #expect(english["stop.\(reason.rawValue)"] != nil)
        }
    }

    @Test func daemonPlistMatchesHelperLabel() throws {
        let url = root.appendingPathComponent("Resources/\(HelperInfo.label).plist")
        let plist = try #require(NSDictionary(contentsOf: url) as? [String: Any])
        #expect(plist["Label"] as? String == HelperInfo.label)
        #expect((plist["MachServices"] as? [String: Bool])?[HelperInfo.label] == true)
    }

    @Test func quotingSurvivesSpecialCharacters() throws {
        #expect(Quoting.appleScript(#"a "b" \c"#) == #""a \"b\" \\c""#)
        let text = #"it's "quoted" $HOME `id` \n"#
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "/usr/bin/printf %s " + Quoting.shell(text)]
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        #expect(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) == text)
    }
}
