import XCTest

extension UserDefaults {
    /// A settings store of its own for one test, kept as a file in the temp folder (a suite
    /// name that is a full path), so a test run never adds files to ~/Library/Preferences.
    /// The system's settings service may write it once more after the test, so it is not
    /// deleted here; the temp folder is cleared by macOS.
    static func forTest(_ prefix: String, in test: XCTestCase) -> UserDefaults? {
        UserDefaults(suiteName: FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)").path)
    }
}
