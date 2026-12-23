import XCTest
@testable import MacOSCleaner

final class LaunchServiceManagerTests: XCTestCase {
    var manager: LaunchServiceManager!
    var tempDir: URL!
    var fileManager: FileManager!

    override func setUp() async throws {
        fileManager = .default
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacOSCleanerTests_Launch_\(UUID().uuidString)", isDirectory: true)

        if fileManager.fileExists(atPath: tempDir.path) {
            try? fileManager.removeItem(at: tempDir)
        }
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)

        manager = LaunchServiceManager(searchPaths: [tempDir.path])
        await manager.setSystemVendorPrefixes(["com.apple."])
    }

    override func tearDown() async throws {
        if fileManager.fileExists(atPath: tempDir.path) {
            try? fileManager.removeItem(at: tempDir)
        }
        await manager.setSystemVendorPrefixes(["com.apple."])
        manager = nil
    }

    // MARK: - Scan Tests

    func testScanDetectsPlists() async throws {
        let plistURL = tempDir.appendingPathComponent("com.test.agent.plist")
        let plistContent: [String: Any] = ["Label": "com.test.agent"]
        let data = try PropertyListSerialization.data(fromPropertyList: plistContent, format: .xml, options: 0)
        try data.write(to: plistURL)

        let services = try await manager.scan()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services.first?.id, "com.test.agent")
        XCTAssertEqual(
            (services.first?.path as NSString?)?.standardizingPath,
            (plistURL.path as NSString).standardizingPath
        )
    }

    func testScanFiltersNonPlists() async throws {
        let txtURL = tempDir.appendingPathComponent("not_a_plist.txt")
        try "test".write(to: txtURL, atomically: true, encoding: .utf8)

        let services = try await manager.scan()
        XCTAssertTrue(services.isEmpty)
    }

    func testScanSortsByName() async throws {
        let plist1 = tempDir.appendingPathComponent("b.plist")
        let plist2 = tempDir.appendingPathComponent("a.plist")

        let data1 = try PropertyListSerialization.data(fromPropertyList: ["Label": "b"], format: .xml, options: 0)
        let data2 = try PropertyListSerialization.data(fromPropertyList: ["Label": "a"], format: .xml, options: 0)

        try data1.write(to: plist1)
        try data2.write(to: plist2)

        let services = try await manager.scan()
        XCTAssertEqual(services.count, 2)
        XCTAssertEqual(services[0].id, "a")
        XCTAssertEqual(services[1].id, "b")
    }

    func testScanDetectsMultiplePaths() async throws {
        let dir1 = tempDir.appendingPathComponent("path1")
        let dir2 = tempDir.appendingPathComponent("path2")
        try fileManager.createDirectory(at: dir1, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: dir2, withIntermediateDirectories: true)

        let plist1 = dir1.appendingPathComponent("1.plist")
        let plist2 = dir2.appendingPathComponent("2.plist")

        try PropertyListSerialization.data(fromPropertyList: ["Label": "1"], format: .xml, options: 0).write(to: plist1)
        try PropertyListSerialization.data(fromPropertyList: ["Label": "2"], format: .xml, options: 0).write(to: plist2)

        let multiManager = LaunchServiceManager(searchPaths: [dir1.path, dir2.path])
        let services = try await multiManager.scan()

        XCTAssertEqual(services.count, 2)
        let labels = Set(services.map { $0.id })
        XCTAssertTrue(labels.contains("1"))
        XCTAssertTrue(labels.contains("2"))
    }

    func testScanAssignsUserCategory() async throws {
        let plist = tempDir.appendingPathComponent("com.user.agent.plist")
        try PropertyListSerialization.data(
            fromPropertyList: ["Label": "com.user.agent"],
            format: .xml, options: 0
        ).write(to: plist)

        let services = try await manager.scan()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services.first?.category, .thirdParty)
    }

    // MARK: - Categorize Logic Tests (no files needed)

    private let fixtureHome = "/Users/test-fixture-home"

    func testCategorizeUserPath() {
        let result = manager.categorize(
            path: "\(fixtureHome)/Library/LaunchAgents/com.user.agent.plist",
            label: "com.user.agent",
            prefixes: ["com.apple."],
            homeDirectory: fixtureHome
        )
        XCTAssertEqual(result, .user)
    }

    func testCategorizeSystemApple() {
        let result = manager.categorize(
            path: "/Library/LaunchDaemons/com.apple.test.plist",
            label: "com.apple.test",
            prefixes: ["com.apple."],
            homeDirectory: fixtureHome
        )
        XCTAssertEqual(result, .system)
    }

    func testCategorizeThirdParty() {
        let result = manager.categorize(
            path: "/Library/LaunchAgents/com.adguard.agent.plist",
            label: "com.adguard.agent",
            prefixes: ["com.apple."],
            homeDirectory: fixtureHome
        )
        XCTAssertEqual(result, .thirdParty)
    }

    func testCategorizeSystemPrefixTakesPrecedenceOverUserPath() {
        let result = manager.categorize(
            path: "\(fixtureHome)/Library/LaunchAgents/com.apple.Safari.plist",
            label: "com.apple.Safari",
            prefixes: ["com.apple."],
            homeDirectory: fixtureHome
        )
        XCTAssertEqual(result, .system)
    }

    func testCategorizeCustomVendor() {
        let result = manager.categorize(
            path: "/Library/LaunchDaemons/com.custom.vendor.plist",
            label: "com.custom.vendor",
            prefixes: ["com.apple.", "com.custom."],
            homeDirectory: fixtureHome
        )
        XCTAssertEqual(result, .system)
    }

    // MARK: - Vendor Prefix Tests

    func testVendorPrefixesDefault() async {
        let prefixes = await manager.systemVendorPrefixes
        XCTAssertEqual(prefixes, ["com.apple."])
    }

    func testAddVendorPrefix() async {
        await manager.addVendorPrefix("com.microsoft.")

        let prefixes = await manager.systemVendorPrefixes
        XCTAssertTrue(prefixes.contains("com.microsoft."))
    }

    func testRemoveVendorPrefix() async {
        await manager.addVendorPrefix("com.test.")
        await manager.removeVendorPrefix("com.test.")

        let prefixes = await manager.systemVendorPrefixes
        XCTAssertFalse(prefixes.contains("com.test."))
    }

    func testSetVendorPrefixes() async {
        await manager.setSystemVendorPrefixes(["com.apple.", "com.custom."])

        let prefixes = await manager.systemVendorPrefixes
        XCTAssertEqual(prefixes, ["com.apple.", "com.custom."])
    }

    func testAddVendorPrefixNoDuplicates() async {
        await manager.addVendorPrefix("com.apple.")
        await manager.addVendorPrefix("com.apple.")

        let prefixes = await manager.systemVendorPrefixes
        let appleCount = prefixes.filter { $0 == "com.apple." }.count
        XCTAssertEqual(appleCount, 1)
    }

    func testRemoveVendorPrefixProtectsApplePrefix() async {
        await manager.removeVendorPrefix("com.apple.")
        let prefixes = await manager.systemVendorPrefixes
        XCTAssertTrue(prefixes.contains("com.apple."))
    }

    func testSetSystemVendorPrefixesRetainsApplePrefix() async {
        await manager.setSystemVendorPrefixes(["com.google."])
        let prefixes = await manager.systemVendorPrefixes
        XCTAssertTrue(prefixes.contains("com.apple."))
        XCTAssertTrue(prefixes.contains("com.google."))
    }

    // MARK: - Delete Service Tests

    func testDeleteSystemServiceThrowsProtectedPath() async throws {
        let service = StartupService(
            id: "com.apple.sys",
            name: "com.apple.sys",
            path: "/System/Library/LaunchDaemons/com.apple.sys.plist",
            isEnabled: true,
            category: .system
        )
        do {
            try await manager.delete(service: service)
            XCTFail("Expected SafetyError.protectedPath")
        } catch let error as SafetyError {
            XCTAssertEqual(error, .protectedPath("/System/Library/LaunchDaemons/com.apple.sys.plist"))
        }
    }

    func testDeleteServiceWithSystemPathThrowsProtectedPath() async throws {
        let service = StartupService(
            id: "com.test.sys",
            name: "com.test.sys",
            path: "/System/Library/LaunchAgents/com.test.sys.plist",
            isEnabled: true,
            category: .thirdParty
        )
        do {
            try await manager.delete(service: service)
            XCTFail("Expected SafetyError.protectedPath")
        } catch let error as SafetyError {
            XCTAssertEqual(error, .protectedPath("/System/Library/LaunchAgents/com.test.sys.plist"))
        }
    }

    func testDeleteUserLaunchAgentSuccess() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer {
            if let root = ctx.allowedRoots.first {
                try? FileManager.default.removeItem(at: root)
            }
        }
        let testTrash = ctx.homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
        try FileManager.default.createDirectory(at: testTrash, withIntermediateDirectories: true)
        let safety = SafetyManager(homeDirectory: ctx.homePath, fileSystemContext: ctx)
        let testTrashManager = TrashManager(safetyManager: safety, trashDirectoryURL: testTrash)

        let agentsDir = ctx.homeDirectory.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: agentsDir, withIntermediateDirectories: true)
        let plistURL = agentsDir.appendingPathComponent("com.test.myagent.plist")
        let plistContent: [String: Any] = ["Label": "com.test.myagent"]
        let data = try PropertyListSerialization.data(fromPropertyList: plistContent, format: .xml, options: 0)
        try data.write(to: plistURL)

        let isolatedManager = LaunchServiceManager(
            searchPaths: [agentsDir.path],
            trashManager: testTrashManager
        )

        let service = StartupService(
            id: "com.test.myagent",
            name: "com.test.myagent",
            path: plistURL.path,
            isEnabled: false,
            category: .user
        )

        try await isolatedManager.delete(service: service)

        XCTAssertFalse(FileManager.default.fileExists(atPath: plistURL.path))
        let trashedFile = testTrash.appendingPathComponent("com.test.myagent.plist")
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashedFile.path))
    }

    // MARK: - Stage 4: RequiresRoot, Orphaned, Location, Signature

    func testRequiresRootCoversLibraryLaunchAgentsAndDaemons() {
        let agent = StartupService(
            id: "com.vendor.agent",
            name: "com.vendor.agent",
            path: "/Library/LaunchAgents/com.vendor.agent.plist",
            isEnabled: true,
            category: .thirdParty
        )
        let daemon = StartupService(
            id: "com.vendor.daemon",
            name: "com.vendor.daemon",
            path: "/Library/LaunchDaemons/com.vendor.daemon.plist",
            isEnabled: true,
            category: .thirdParty
        )
        let userAgent = StartupService(
            id: "com.user.agent",
            name: "com.user.agent",
            path: "/Users/test/Library/LaunchAgents/com.user.agent.plist",
            isEnabled: true,
            category: .user
        )
        XCTAssertTrue(agent.requiresRoot)
        XCTAssertTrue(daemon.requiresRoot)
        XCTAssertFalse(userAgent.requiresRoot)
    }

    func testScanDetectsOrphanedAndSuspiciousLocationsAndUnsignedNeedsAttention() async throws {
        let missingPlist = tempDir.appendingPathComponent("com.test.orphan.plist")
        let missingContent: [String: Any] = [
            "Label": "com.test.orphan",
            "ProgramArguments": ["/nonexistent/path/to/binary"]
        ]
        try PropertyListSerialization.data(fromPropertyList: missingContent, format: .xml, options: 0).write(to: missingPlist)

        let tmpExec = tempDir.appendingPathComponent("tmp_runner")
        try Data("#!/bin/sh\necho hi\n".utf8).write(to: tmpExec)

        let hiddenDir = tempDir.appendingPathComponent(".hidden", isDirectory: true)
        try fileManager.createDirectory(at: hiddenDir, withIntermediateDirectories: true)
        let hiddenExec = hiddenDir.appendingPathComponent("daemon")
        try Data("#!/bin/sh\necho hi\n".utf8).write(to: hiddenExec)

        let hiddenPlist = tempDir.appendingPathComponent("com.test.hidden.plist")
        let hiddenContent: [String: Any] = [
            "Label": "com.test.hidden",
            "Program": hiddenExec.path
        ]
        try PropertyListSerialization.data(fromPropertyList: hiddenContent, format: .xml, options: 0).write(to: hiddenPlist)

        let stubManager = LaunchServiceManager(
            searchPaths: [tempDir.path],
            signatureChecker: { _ in CodeSignatureInfo(isSigned: false, isValid: false) }
        )
        let services = try await stubManager.scan()
        XCTAssertEqual(services.count, 2)

        let orphan = services.first { $0.id == "com.test.orphan" }
        XCTAssertEqual(orphan?.isOrphaned, true)
        XCTAssertEqual(orphan?.needsAttention, true)
        XCTAssertNil(orphan?.signature)

        let hidden = services.first { $0.id == "com.test.hidden" }
        XCTAssertEqual(hidden?.isOrphaned, false)
        XCTAssertEqual(hidden?.executableLocation, .hiddenDirectory)
        XCTAssertEqual(hidden?.needsAttention, true)
        XCTAssertEqual(hidden?.signature?.isSigned, false)

        XCTAssertEqual(ExecutableLocation.classify(path: "/tmp/evil"), .temporaryDirectory)
        XCTAssertEqual(ExecutableLocation.classify(path: "/private/var/tmp/evil"), .temporaryDirectory)
        XCTAssertEqual(ExecutableLocation.classify(path: "/Applications/Notes.app/Contents/MacOS/Notes"), .standard)
    }

    func testCodeSignatureInfoSecStaticCodeAppleBinary() async {
        let info = await CodeSignatureInfo.check(path: "/bin/ls")
        XCTAssertTrue(info.isSigned)
        XCTAssertTrue(info.isValid)
        XCTAssertTrue(info.isAppleSigned)
    }

    func testDisableAndEnableLoginItemStripsBTMPrefixAndUpdatesStatus() async throws {
        var recordedArgs: [[String]] = []
        let mockRunner = MockCommandRunner()
        mockRunner.runHandler = { command, args in
            if command == "/bin/launchctl" {
                recordedArgs.append(args)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let btmManager = LaunchServiceManager(
            commandRunner: mockRunner,
            searchPaths: [tempDir.path]
        )
        let monitorItem = StartupService(
            id: "4.com.nektony.App-Cleaner-SIII-Monitor|",
            name: "App Cleaner Monitor N",
            path: "4.com.nektony.App-Cleaner-SIII-Monitor",
            isEnabled: true,
            category: .user,
            isLoginItem: true
        )

        let ids = LaunchServiceManager.loginItemIdentifiers(for: monitorItem)
        XCTAssertEqual(ids.rawIdentifier, "4.com.nektony.App-Cleaner-SIII-Monitor")
        XCTAssertEqual(ids.bundleID, "com.nektony.App-Cleaner-SIII-Monitor")

        try await btmManager.disable(service: monitorItem)
        let uid = getuid()
        XCTAssertTrue(recordedArgs.contains(["disable", "gui/\(uid)/com.nektony.App-Cleaner-SIII-Monitor"]))
        XCTAssertTrue(recordedArgs.contains(["bootout", "gui/\(uid)/com.nektony.App-Cleaner-SIII-Monitor"]))

        recordedArgs.removeAll()
        try await btmManager.enable(service: monitorItem)
        XCTAssertTrue(recordedArgs.contains(["enable", "gui/\(uid)/com.nektony.App-Cleaner-SIII-Monitor"]))
    }

    func testDisableLaunchAgentStopsItUnlessItsAppIsOpen() async throws {
        for isOpen in [true, false] {
            var recordedArgs: [[String]] = []
            let mockRunner = MockCommandRunner()
            mockRunner.runHandler = { _, args in
                recordedArgs.append(args)
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            let manager = LaunchServiceManager(
                commandRunner: mockRunner,
                searchPaths: [tempDir.path],
                isAppOpen: { _ in isOpen }
            )
            let agent = StartupService(
                id: "com.test.editor",
                name: "com.test.editor",
                path: tempDir.appendingPathComponent("com.test.editor.plist").path,
                isEnabled: true,
                category: .user,
                executablePath: "/Applications/Editor.app/Contents/MacOS/Editor"
            )
            try await manager.disable(service: agent)
            let target = "gui/\(getuid())/com.test.editor"
            XCTAssertTrue(recordedArgs.contains(["disable", target]))
            XCTAssertEqual(recordedArgs.contains(["bootout", target]), !isOpen)
        }
    }
}
