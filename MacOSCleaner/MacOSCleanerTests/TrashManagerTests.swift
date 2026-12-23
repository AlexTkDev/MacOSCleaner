import XCTest
@testable import MacOSCleaner

final class TrashManagerTests: XCTestCase {
    var trashManager: TrashManager!
    var fileSystemContext: FileSystemContext!
    var tempDirectory: URL!
    var trashDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        fileSystemContext = try FileSystemContext.isolatedTestRoot()
        let safety = SafetyManager(
            homeDirectory: fileSystemContext.homePath,
            fileSystemContext: fileSystemContext
        )
        trashDirectory = fileSystemContext.homeDirectory
            .appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: trashDirectory, withIntermediateDirectories: true)
        trashManager = TrashManager(safetyManager: safety, trashDirectoryURL: trashDirectory)
        tempDirectory = fileSystemContext.homeDirectory
            .appendingPathComponent("Library/Application Support/MacOSCleanerTests_Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root = fileSystemContext?.allowedRoots.first {
            try? FileManager.default.removeItem(at: root)
        }
        fileSystemContext = nil
        trashManager = nil
        tempDirectory = nil
        trashDirectory = nil
        try super.tearDownWithError()
    }

    func testTrashItemSuccess() async throws {
        let fileURL = tempDirectory.appendingPathComponent("test_file.txt")
        try "test".data(using: .utf8)!.write(to: fileURL)

        let trashed = try await trashManager.trashItem(at: fileURL, policy: .cleanup)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashed.path))
        XCTAssertEqual(trashed.deletingLastPathComponent().path, trashDirectory.path)
    }

    func testTrashProtectedPathThrowsSafetyError() async throws {
        let protectedURL = URL(fileURLWithPath: "/System/Library")
        let safety = SafetyManager(
            homeDirectory: fileSystemContext.homePath,
            fileSystemContext: fileSystemContext
        )
        do {
            try safety.validate(url: protectedURL, policy: .cleanup)
            XCTFail("Expected SafetyError")
        } catch let safetyError as SafetyError {
            if case .protectedPath = safetyError {
                // ok
            } else {
                XCTFail("Expected .protectedPath, got \(safetyError)")
            }
        } catch {
            XCTFail("Expected SafetyError, got \(error)")
        }
    }

    func testTrashNonExistentFileThrowsTrashError() async throws {
        let nonExistentURL = tempDirectory.appendingPathComponent("does_not_exist.txt")
        do {
            _ = try await trashManager.trashItem(at: nonExistentURL)
            XCTFail("Expected TrashError or SafetyError")
        } catch is TrashError {
            // Expected
        } catch is SafetyError {
            // Also acceptable under fail-closed context
        } catch {
            XCTFail("Expected TrashError/SafetyError, got \(error)")
        }
    }

    func testPermanentlyDeleteSuccess() async throws {
        let fileURL = trashDirectory.appendingPathComponent("perm_delete_test.txt")
        guard let data = "hello world".data(using: .utf8) else {
            XCTFail("Data encoding failed")
            return
        }
        try data.write(to: fileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        let freed = try await trashManager.permanentlyDelete(urls: [fileURL])
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertGreaterThan(freed, 0)
    }

    func testPermanentlyDeleteDirectory() async throws {
        let subDir = trashDirectory.appendingPathComponent("subfolder", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let fileInside = subDir.appendingPathComponent("file.bin")
        try Data(repeating: 0x42, count: 1024).write(to: fileInside)

        XCTAssertTrue(FileManager.default.fileExists(atPath: subDir.path))
        let freed = try await trashManager.permanentlyDelete(urls: [subDir])
        XCTAssertFalse(FileManager.default.fileExists(atPath: subDir.path))
        XCTAssertGreaterThanOrEqual(freed, 1024)
    }

    func testPermanentlyDeleteSelectiveDoesNotTouchOtherFilesInTrash() async throws {
        let fileToDelete = trashDirectory.appendingPathComponent("delete_me.txt")
        let thirdPartyFile = trashDirectory.appendingPathComponent("keep_me_finder.txt")
        try "delete".data(using: .utf8)!.write(to: fileToDelete)
        try "keep".data(using: .utf8)!.write(to: thirdPartyFile)

        let freed = try await trashManager.permanentlyDelete(urls: [fileToDelete])
        XCTAssertGreaterThan(freed, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileToDelete.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: thirdPartyFile.path), "Unrelated files in Trash must never be deleted")
    }

    func testPermanentlyDeleteRefusesTrashFolderItself() async throws {
        let freed = try await trashManager.permanentlyDelete(urls: [trashDirectory])
        XCTAssertEqual(freed, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashDirectory.path), ".Trash folder itself must never be removed")
    }

    func testPermanentlyDeleteRefusesSystemTrashFolderItself() async throws {
        let systemTrash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        let freed = try await trashManager.permanentlyDelete(urls: [systemTrash])
        XCTAssertEqual(freed, 0)
    }

    func testPermanentlyDeleteRefusesPathOutsideTrash() async throws {
        let outside = tempDirectory.appendingPathComponent("outside.txt")
        try "keep".write(to: outside, atomically: true, encoding: .utf8)
        let freed = try await trashManager.permanentlyDelete(urls: [outside])
        XCTAssertEqual(freed, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    func testTrashItemNameCollisionDoesNotOverwrite() async throws {
        let existing = trashDirectory.appendingPathComponent("same.txt")
        try "old".write(to: existing, atomically: true, encoding: .utf8)
        let source = tempDirectory.appendingPathComponent("same.txt")
        try "new".write(to: source, atomically: true, encoding: .utf8)

        let trashed = try await trashManager.trashItem(at: source, policy: .cleanup)
        let kept = try String(contentsOf: existing, encoding: .utf8)
        let moved = try String(contentsOf: trashed, encoding: .utf8)
        XCTAssertEqual(kept, "old")
        XCTAssertEqual(moved, "new")
        XCTAssertNotEqual(trashed.standardizedFileURL.path, existing.standardizedFileURL.path)
    }

    func testTrashErrorClassifyMapsPOSIXCocoaAndUnderlyingErrors() {
        let url = URL(fileURLWithPath: "/tmp/sample.zip")

        XCTAssertEqual(
            TrashError.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(EBUSY)), url: url),
            .itemInUse("sample.zip")
        )
        XCTAssertEqual(
            TrashError.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)), url: url),
            .permissionDenied("sample.zip")
        )
        XCTAssertEqual(
            TrashError.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)), url: url),
            .permissionDenied("sample.zip")
        )
        XCTAssertEqual(
            TrashError.classify(NSError(domain: NSCocoaErrorDomain, code: NSFileLockingError), url: url),
            .itemInUse("sample.zip")
        )
        XCTAssertEqual(
            TrashError.classify(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError), url: url),
            .permissionDenied("sample.zip")
        )

        let underlying = NSError(domain: NSPOSIXErrorDomain, code: Int(EBUSY))
        let wrapped = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileWriteUnknownError,
            userInfo: [NSUnderlyingErrorKey: underlying]
        )
        XCTAssertEqual(TrashError.classify(wrapped, url: url), .itemInUse("sample.zip"))
        XCTAssertEqual(
            TrashError.classify(
                NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)),
                url: URL(fileURLWithPath: "/Applications/Demo.app")
            ),
            .appManagementRequired("Demo.app")
        )
    }

    func testTrashErrorLocalizedDescriptionIsNeverGenericErrorZero() {
        let cases: [TrashError] = [
            .applicationRunning("Demo.app"),
            .diskImageMounted("Install.dmg"),
            .itemInUse("busy.bin"),
            .permissionDenied("file.txt"),
            .appManagementRequired("Demo.app"),
            .protectedPath("/Library"),
            .itemNotFound("gone.txt"),
            .adminCancelled,
            .trashOperationFailed("disk full"),
        ]
        for error in cases {
            let text = error.localizedDescription
            XCTAssertFalse(text.isEmpty, "\(error)")
            XCTAssertFalse(text.contains("TrashError error 0"), text)
            XCTAssertFalse(text.contains("error 0"), text)
        }
    }

    func testTrashBatchSkipsProtectedPathAndTrashesTheRest() async throws {
        let valid = tempDirectory.appendingPathComponent("keep_and_trash.txt")
        try "payload".write(to: valid, atomically: true, encoding: .utf8)
        let protected = fileSystemContext.homeDirectory.appendingPathComponent("Library", isDirectory: true)

        let result = try await trashManager.trashBatch(urls: [protected, valid], policy: .cleanup)
        XCTAssertEqual(result.skippedProtected.count, 1)
        XCTAssertNotNil(result.skippedProtected[protected] ?? result.skippedProtected.first?.value)
        XCTAssertFalse(FileManager.default.fileExists(atPath: valid.path))
        XCTAssertEqual(result.trashed.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.trashed[0].path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: protected.path))
    }

    func testPrivilegedFallbackRunsOnceWithUniqueTrashTarget() async throws {
        let locked = tempDirectory.appendingPathComponent("locked-src", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let source = locked.appendingPathComponent("Same.app", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try "bin".write(to: source.appendingPathComponent("Same"), atomically: true, encoding: .utf8)
        let existing = trashDirectory.appendingPathComponent("Same.app", isDirectory: true)
        try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
        try "old".write(to: existing.appendingPathComponent("Same"), atomically: true, encoding: .utf8)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let recorder = PrivilegedRecorder()
        recorder.unlockDirectories = [locked]
        recorder.executeShell = true
        let safety = SafetyManager(homeDirectory: fileSystemContext.homePath, fileSystemContext: fileSystemContext)
        let manager = TrashManager(
            safetyManager: safety,
            trashDirectoryURL: trashDirectory,
            privilegedRunner: recorder.runner
        )

        let result = try await manager.trashBatch(urls: [source], policy: .uninstall)
        XCTAssertEqual(recorder.commands.count, 1)
        let command = recorder.commands[0]
        XCTAssertTrue(command.contains("/bin/mv -- "), command)
        XCTAssertTrue(command.contains("/usr/sbin/chown -R "), command)
        XCTAssertTrue(command.contains("Same 1.app") || command.contains(ShellQuoting.shellQuoted(trashDirectory.appendingPathComponent("Same 1.app").path)), command)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: existing.path))
        XCTAssertEqual(result.trashed.count, 1)
        XCTAssertTrue(result.usedPrivilegedFallback)
        XCTAssertEqual(try String(contentsOf: existing.appendingPathComponent("Same"), encoding: .utf8), "old")
    }

    func testPrivilegedFallbackAdminCancelLeavesFilesInPlace() async throws {
        let locked = tempDirectory.appendingPathComponent("locked-cancel", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let source = locked.appendingPathComponent("Keep.app", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let recorder = PrivilegedRecorder()
        recorder.error = PrivilegedTaskRunner.PrivilegedError.cancelled
        let safety = SafetyManager(homeDirectory: fileSystemContext.homePath, fileSystemContext: fileSystemContext)
        let manager = TrashManager(
            safetyManager: safety,
            trashDirectoryURL: trashDirectory,
            privilegedRunner: recorder.runner
        )

        let result = try await manager.trashBatch(urls: [source], policy: .uninstall)
        XCTAssertEqual(recorder.commands.count, 1)
        XCTAssertEqual(result.failures[source] ?? result.failures.values.first, .adminCancelled)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(result.trashed.isEmpty)
    }

    func testBypassTrashPrivilegedFallbackUsesRemoveAsAdmin() async throws {
        let locked = tempDirectory.appendingPathComponent("locked-bypass", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let source = locked.appendingPathComponent("Wipe.app", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let recorder = PrivilegedRecorder()
        recorder.unlockDirectories = [locked]
        recorder.executeShell = true
        let safety = SafetyManager(homeDirectory: fileSystemContext.homePath, fileSystemContext: fileSystemContext)
        let manager = TrashManager(
            safetyManager: safety,
            trashDirectoryURL: trashDirectory,
            privilegedRunner: recorder.runner
        )

        let result = try await manager.removeBatch(urls: [source], bypassTrash: true, policy: .uninstall)
        XCTAssertEqual(recorder.commands.count, 1)
        XCTAssertTrue(recorder.commands[0].contains("/bin/rm -rf -- "), recorder.commands[0])
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertEqual(result.trashed.count, 1)
    }

    func testPermanentlyDeletePrivilegedFallbackUsesRemoveAsAdmin() async throws {
        let locked = trashDirectory.appendingPathComponent("locked-perm", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try "x".write(to: locked.appendingPathComponent("item.txt"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: trashDirectory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: trashDirectory.path) }

        let recorder = PrivilegedRecorder()
        recorder.unlockDirectories = [trashDirectory]
        recorder.executeShell = true
        let safety = SafetyManager(homeDirectory: fileSystemContext.homePath, fileSystemContext: fileSystemContext)
        let manager = TrashManager(
            safetyManager: safety,
            trashDirectoryURL: trashDirectory,
            privilegedRunner: recorder.runner
        )

        _ = try await manager.permanentlyDelete(urls: [locked], measureFreed: false)
        XCTAssertEqual(recorder.commands.count, 1)
        XCTAssertTrue(recorder.commands[0].contains("/bin/rm -rf -- "), recorder.commands[0])
        XCTAssertFalse(FileManager.default.fileExists(atPath: locked.path))
    }

    func testDefaultTrashManagerDoesNotEnablePrivilegedFallbackUnderTests() async {
        let allowed = await trashManager.allowsPrivilegedFallback
        XCTAssertFalse(allowed)
        XCTAssertTrue(AppQuitter.isRunningUnderTests)
    }
}

/// Records privileged commands and optionally executes them without AppleScript.
final class PrivilegedRecorder: @unchecked Sendable {
    var commands: [String] = []
    var error: Error?
    var unlockDirectories: [URL] = []
    var executeShell = false

    var runner: PrivilegedCommandRunning {
        { [self] command in
            try await self.run(command)
        }
    }

    private func run(_ command: String) async throws -> String {
        commands.append(command)
        if let error { throw error }
        for directory in unlockDirectories {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        }
        guard executeShell else { return "" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw TrashError.trashOperationFailed("mock privileged command failed")
        }
        return ""
    }
}
