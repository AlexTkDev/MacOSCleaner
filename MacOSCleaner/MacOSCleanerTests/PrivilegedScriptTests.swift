import XCTest
@testable import MacOSCleaner

final class PrivilegedScriptTests: XCTestCase {
    func testAppleScriptRoundTripPreservesShellMetacharacters() throws {
        let samples = [
            "plain",
            "a'b",
            "q\"w",
            "a\\b",
            "a$b",
            "a`c",
            "a b",
            "юникод",
            "~$doc.docx",
        ]
        for sample in samples {
            let command = "printf %s \(ShellQuoting.shellQuoted(sample))"
            let source = try PrivilegedTaskRunner.appleScriptSource(command: command, administrator: false)
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            XCTAssertNil(error, "\(sample): \(String(describing: error))")
            XCTAssertEqual(result?.stringValue, sample, sample)
        }
    }

    func testNewlineInCommandIsRejected() {
        XCTAssertThrowsError(try PrivilegedTaskRunner.escapedForAppleScriptString("printf %s 'a\nb'")) { error in
            guard case PrivilegedTaskRunner.PrivilegedError.invalidCommand = error else {
                XCTFail("Expected invalidCommand, got \(error)")
                return
            }
        }
    }

    func testTrashMoveAsAdminCommandUsesUniqueTargetAndQuotedPaths() throws {
        let command = try PrivilegedTaskRunner.trashMoveAsAdminCommand(
            moves: [
                (source: "/Applications/Demo App.app", destination: "/Users/test/.Trash/Demo App 1.app")
            ],
            uid: 501,
            gid: 20
        )
        XCTAssertTrue(command.contains("/bin/mv -- "))
        XCTAssertTrue(command.contains(ShellQuoting.shellQuoted("/Applications/Demo App.app")))
        XCTAssertTrue(command.contains(ShellQuoting.shellQuoted("/Users/test/.Trash/Demo App 1.app")))
        XCTAssertTrue(command.contains("/usr/sbin/chown -R 501:20 "))
        XCTAssertFalse(command.contains("/Users/test/.Trash/'"))
    }

    func testRemoveAsAdminCommandQuotesPaths() throws {
        let command = try PrivilegedTaskRunner.removeAsAdminCommand([
            URL(fileURLWithPath: "/Applications/Demo App.app")
        ])
        XCTAssertTrue(command.hasPrefix("/bin/rm -rf -- "))
        XCTAssertTrue(command.contains(ShellQuoting.shellQuoted("/Applications/Demo App.app")))
    }

    func testCancellationDetection() {
        XCTAssertTrue(PrivilegedTaskRunner.isCancellation(PrivilegedTaskRunner.PrivilegedError.cancelled))
        XCTAssertTrue(PrivilegedTaskRunner.isCancellation(PrivilegedTaskRunner.PrivilegedError.appleScriptFailed("User canceled.")))
        XCTAssertFalse(PrivilegedTaskRunner.isCancellation(PrivilegedTaskRunner.PrivilegedError.executionFailed))
    }

    func testJoinedAdminCommandChainsSuffixWithAnd() {
        let joined = PrivilegedTaskRunner.joinedAdminCommand(
            prefix: ["launchctl bootout system/a", "launchctl bootout system/b"],
            body: "/bin/mv -- /a /b",
            suffix: ["/usr/sbin/pkgutil --forget com.example.app"]
        )
        XCTAssertEqual(
            joined,
            "launchctl bootout system/a; launchctl bootout system/b; /bin/mv -- /a /b && /usr/sbin/pkgutil --forget com.example.app"
        )
    }
}
