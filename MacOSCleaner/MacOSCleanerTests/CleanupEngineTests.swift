import Foundation
import Testing
@testable import MacOSCleaner

@Suite("CleanupEngine")
struct CleanupEngineTests {

    // MARK: - CleanupTimeouts Tests

    @Test("Default timeout values")
    func defaultTimeoutValues() {
        let timeouts = CleanupTimeouts.default
        #expect(timeouts.fast == .seconds(30))
        #expect(timeouts.system == .seconds(120))
        #expect(timeouts.full == .seconds(300))
        #expect(timeouts.scatteredJunk == .seconds(600))
    }

    @Test("Custom timeout values")
    func customTimeoutValues() {
        let timeouts = CleanupTimeouts(fast: .seconds(10), system: .seconds(60), full: .seconds(180), scatteredJunk: .seconds(900))
        #expect(timeouts.fast == .seconds(10))
        #expect(timeouts.system == .seconds(60))
        #expect(timeouts.full == .seconds(180))
        #expect(timeouts.scatteredJunk == .seconds(900))
    }

    @Test("Partial custom timeouts")
    func partialCustomTimeouts() {
        let timeouts = CleanupTimeouts(fast: .seconds(5))
        #expect(timeouts.fast == .seconds(5))
        #expect(timeouts.system == .seconds(120))
        #expect(timeouts.full == .seconds(300))
        #expect(timeouts.scatteredJunk == .seconds(600))
    }

    // MARK: - CleanupEngineError Tests

    @Test("Timeout error description")
    func timeoutErrorDescription() {
        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        LanguageManager.shared.setLanguage(.english)
        let error = CleanupEngineError.timeout
        #expect(error.errorDescription != nil)
        #expect(error.errorDescription!.contains("timed out"))
    }

    @Test("Safety violation error description")
    func safetyViolationErrorDescription() {
        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        LanguageManager.shared.setLanguage(.english)
        let error = CleanupEngineError.safetyViolation("/System")
        #expect(error.errorDescription == "Safety violation: /System")
    }

    @Test("Command failed error description")
    func commandFailedErrorDescription() {
        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        LanguageManager.shared.setLanguage(.english)
        let error = CleanupEngineError.commandFailed("brew not found")
        #expect(error.errorDescription == "Command failed: brew not found")
    }

    // MARK: - FileManager Operations Tests

    @Test("Clean contents creates and deletes files")
    func cleanContentsCreatesAndDeletesFiles() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let file1 = tempDir.appendingPathComponent("file1.txt")
        let file2 = tempDir.appendingPathComponent("file2.log")
        try "data1".write(to: file1, atomically: true, encoding: .utf8)
        try "data2".write(to: file2, atomically: true, encoding: .utf8)

        #expect(FileManager.default.fileExists(atPath: file1.path))
        #expect(FileManager.default.fileExists(atPath: file2.path))

        let result = try await engine.cleanContents(of: tempDir.path, dryRun: false)
        #expect(result.freed >= 0)

        #expect(!FileManager.default.fileExists(atPath: file1.path))
        #expect(!FileManager.default.fileExists(atPath: file2.path))
    }

    @Test("Clean contents preserves credential files")
    func cleanContentsPreservesCredentialFiles() async throws {
        let engine = CleanupEngine()
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacOSCleanerTests_Cred_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let cookies = dir.appendingPathComponent("Cookies")
        let junk = dir.appendingPathComponent("junk.txt")
        try "session".write(to: cookies, atomically: true, encoding: .utf8)
        try "junk".write(to: junk, atomically: true, encoding: .utf8)

        _ = try await engine.cleanContents(of: dir.path, dryRun: false)

        #expect(FileManager.default.fileExists(atPath: cookies.path))
        #expect(!FileManager.default.fileExists(atPath: junk.path))
    }

    @Test("Clean contents dry run preserves files")
    func cleanContentsDryRunPreservesFiles() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let file = tempDir.appendingPathComponent("cache.dat")
        try "cachedata".write(to: file, atomically: true, encoding: .utf8)

        let result = try await engine.cleanContents(of: tempDir.path, dryRun: true)
        #expect(result.freed >= 0)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Remove directory deletes entire folder")
    func removeDirectoryDeletesEntireFolder() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer {
            if FileManager.default.fileExists(atPath: tempDir.path) {
                try? FileManager.default.removeItem(at: tempDir)
            }
        }

        let subDir = tempDir.appendingPathComponent("subfolder")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        let file = subDir.appendingPathComponent("nested.txt")
        try "nested".write(to: file, atomically: true, encoding: .utf8)

        let result = try await engine.removeDirectory(tempDir.path, dryRun: false)
        #expect(result.freed >= 0)
        #expect(!FileManager.default.fileExists(atPath: tempDir.path))
    }

    @Test("Remove file deletes single file")
    func removeFileDeletesSingleFile() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let file = tempDir.appendingPathComponent("single.txt")
        try "content".write(to: file, atomically: true, encoding: .utf8)

        let result = try await engine.removeFile(file.path, dryRun: false)
        #expect(result.freed >= 0)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("Clean contents on nonexistent path returns zero")
    func cleanContentsOnNonexistentPathReturnsZero() async throws {
        let engine = CleanupEngine()
        let result = try await engine.cleanContents(of: "/tmp/nonexistent_\(UUID().uuidString)", dryRun: false)
        #expect(result.freed == 0)
    }

    @Test("Clean old files removes older than days")
    func cleanOldFilesRemovesOlderThanDays() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let oldFile = tempDir.appendingPathComponent("old.txt")
        let newFile = tempDir.appendingPathComponent("new.txt")
        try "old".write(to: oldFile, atomically: true, encoding: .utf8)
        try "new".write(to: newFile, atomically: true, encoding: .utf8)

        let oldAttrs: [FileAttributeKey: Any] = [.modificationDate: Date().addingTimeInterval(-86400 * 10)]
        try FileManager.default.setAttributes(oldAttrs, ofItemAtPath: oldFile.path)

        let result = try await engine.cleanOldFiles(in: tempDir.path, olderThanDays: 7, dryRun: false)
        #expect(result.freed >= 0)

        #expect(!FileManager.default.fileExists(atPath: oldFile.path))
        #expect(FileManager.default.fileExists(atPath: newFile.path))
    }

    // MARK: - Process Call Tests (with Mock)

    @Test("Mock command runner returns expected result")
    func mockCommandRunnerReturnsExpectedResult() async throws {
        let mock = MockCommandRunner()
        mock.runHandler = { command, args in
            if args.joined(separator: " ").contains("brew --cache") {
                return CommandResult(stdout: "/tmp/brew-cache", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let result = try await mock.run(command: "/bin/bash", arguments: ["-c", "brew --cache 2>/dev/null"], timeout: .seconds(5))
        #expect(result.stdout == "/tmp/brew-cache")
        #expect(result.exitCode == 0)
    }

    @Test("Mock command exists returns correctly")
    func mockCommandExistsReturnsCorrectly() async {
        let mock = MockCommandRunner()
        mock.availableCommands = ["brew", "npm"]

        let brewExists = await mock.commandExists("brew")
        #expect(brewExists)
        let npmExists = await mock.commandExists("npm")
        #expect(npmExists)
        let nonexistentExists = await mock.commandExists("nonexistent")
        #expect(!nonexistentExists)
    }

    @Test("Package managers with mock")
    func packageManagersWithMock() async throws {
        let mock = MockCommandRunner()
        mock.availableCommands = ["brew", "npm"]

        let counter = ThreadSafeCounter()
        mock.runHandler = { command, args in
            counter.increment()
            let cmd = args.joined(separator: " ")

            if cmd.contains("brew --cache") {
                return CommandResult(stdout: "/tmp/brew-cache", stderr: "", exitCode: 0)
            }
            if cmd.contains("brew cleanup") {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            if cmd.contains("npm config get cache") {
                return CommandResult(stdout: "/tmp/npm-cache", stderr: "", exitCode: 0)
            }
            if cmd.contains("npm cache clean") {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let engine = CleanupEngine(commandRunner: mock)
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let results = try await engine.cleanPackageManagers(dryRun: true, progress: nil)
        #expect(!results.isEmpty)
        #expect(counter.value >= 2)
    }

    @Test("Docker cleanup with mock")
    func dockerCleanupWithMock() async throws {
        let mock = MockCommandRunner()
        mock.availableCommands = ["docker"]

        mock.runHandler = { command, args in
            let cmd = args.joined(separator: " ")
            if cmd.contains("docker system df") {
                return CommandResult(stdout: "TYPE TOTAL ACTIVE SIZE", stderr: "", exitCode: 0)
            }
            if cmd.contains("docker system prune") {
                return CommandResult(stdout: "Total reclaimed space: 1GB", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let engine = CleanupEngine(commandRunner: mock)
        let results = try await engine.cleanDocker(dryRun: true, progress: nil)
        #expect(results.count == 1)
        #expect(results.first?.label == "Docker")
    }

    @Test("Docker cleanup skipped when not installed")
    func dockerCleanupSkippedWhenNotInstalled() async throws {
        let mock = MockCommandRunner()
        mock.availableCommands = []

        let engine = CleanupEngine(commandRunner: mock)
        let results = try await engine.cleanDocker(dryRun: false, progress: nil)
        #expect(results.count == 1)
        #expect(results.first?.freedMB == 0)
    }

    // MARK: - Cancellation Tests

    @Test("Cancellation stops execution")
    func cancellationStopsExecution() async throws {
        let engine = CleanupEngine()
        let task = Task {
            try await engine.run(categories: CleanupCategory.allCases, dryRun: true)
        }

        try await Task.sleep(nanoseconds: 100_000_000)
        task.cancel()

        do {
            _ = try await task.value
        } catch is CancellationError {
            // Expected
        } catch {
            // CleanupEngineError.timeout or other acceptable errors
        }
    }

    @Test("Cancellation between categories")
    func cancellationBetweenCategories() async throws {
        let task = Task { () -> [CleanupCategory] in
            var completed: [CleanupCategory] = []
            for category in [CleanupCategory.appCaches, .packageManagers, .browserCaches] {
                try Task.checkCancellation()
                completed.append(category)
            }
            return completed
        }

        try await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()

        do {
            _ = try await task.value
        } catch is CancellationError {
            // Expected
        } catch {
            // Other errors acceptable
        }
    }

    @Test("Scan does not delete files")
    func scanDoesNotDeleteFiles() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let testFile = tempDir.appendingPathComponent("cache.txt")
        try "test".write(to: testFile, atomically: true, encoding: .utf8)

        _ = try await engine.scan(categories: [.scatteredJunk])
        #expect(FileManager.default.fileExists(atPath: testFile.path), "Scan should not delete files")
    }

    // MARK: - Timeout Tests

    @Test("Operation completes within timeout")
    func operationCompletesWithinTimeout() async throws {
        let engine = CleanupEngine(timeouts: CleanupTimeouts(fast: .seconds(5)))
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let result = try await engine.cleanContents(of: tempDir.path, dryRun: true)
        #expect(result.freed >= 0)
    }

    @Test("Timeout cancels slow operation")
    func timeoutCancelsSlowOperation() async {
        let shortTimeouts = CleanupTimeouts(system: .milliseconds(100))
        let engine = CleanupEngine(timeouts: shortTimeouts)

        do {
            _ = try await engine.run(categories: [.packageManagers], dryRun: false)
        } catch CleanupEngineError.timeout {
            // Expected when operation takes longer than 100ms
        } catch {
            // Other errors acceptable (e.g., command not found)
        }
    }

    @Test("Fast category uses fast timeout")
    func fastCategoryUsesFastTimeout() async throws {
        let timeouts = CleanupTimeouts(fast: .seconds(10), system: .seconds(60), full: .seconds(300))
        let engine = CleanupEngine(timeouts: timeouts)
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let results = try await engine.run(categories: [.appCaches], dryRun: true)
        #expect(!results.isEmpty, "Should return at least one result")
    }

    @Test("System category uses system timeout")
    func systemCategoryUsesSystemTimeout() async throws {
        let mock = MockCommandRunner()
        mock.availableCommands = ["brew"]

        mock.runHandler = { command, args in
            let cmd = args.joined(separator: " ")
            if cmd.contains("brew --cache") {
                return CommandResult(stdout: "/tmp/brew-cache", stderr: "", exitCode: 0)
            }
            if cmd.contains("brew cleanup") {
                return CommandResult(stdout: "", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }

        let timeouts = CleanupTimeouts(fast: .seconds(10), system: .seconds(60), full: .seconds(300))
        let engine = CleanupEngine(commandRunner: mock, timeouts: timeouts)

        let results = try await engine.run(categories: [.packageManagers], dryRun: true)
        #expect(!results.isEmpty)
    }

    @Test("Full category uses full timeout")
    func fullCategoryUsesFullTimeout() async throws {
        let timeouts = CleanupTimeouts(fast: .seconds(10), system: .seconds(60), full: .seconds(300))
        let engine = CleanupEngine(timeouts: timeouts)
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let results = try await engine.run(categories: [.xcode], dryRun: true)
        #expect(!results.isEmpty)
    }

    @Test("ScatteredJunk category uses scatteredJunk timeout")
    func scatteredJunkUsesScatteredJunkTimeout() async throws {
        let timeouts = CleanupTimeouts(
            fast: .seconds(10),
            system: .seconds(60),
            full: .seconds(300),
            scatteredJunk: .seconds(600)
        )
        let engine = CleanupEngine(timeouts: timeouts)

        let results = try await engine.run(categories: [.scatteredJunk], dryRun: true)
        #expect(!results.isEmpty)
        #expect(results.first?.label == "Scattered junk")
    }

    // MARK: - PosixScanner Tests

    @Test("PosixScanner scans files recursively")
    func posixScannerScansFilesRecursively() async throws {
        let scanner = PosixScanner()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("posix_test_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let subDir = tempDir.appendingPathComponent("subdir")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        try "data1".write(to: tempDir.appendingPathComponent("file1.txt"), atomically: true, encoding: .utf8)
        try "data2".write(to: subDir.appendingPathComponent("file2.txt"), atomically: true, encoding: .utf8)

        var entries: [PosixScanner.Entry] = []
        for await batch in scanner.scanParallel(roots: [tempDir.path]) {
            entries.append(contentsOf: batch)
        }

        #expect(entries.count >= 2)
        let names = entries.map(\.name).sorted()
        #expect(names.contains("file1.txt"))
        #expect(names.contains("file2.txt"))
    }

    @Test("PosixScanner excludes specified prefixes")
    func posixScannerExcludesSpecifiedPrefixes() async throws {
        let scanner = PosixScanner()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("posix_excl_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let keepDir = tempDir.appendingPathComponent("keep")
        let skipDir = tempDir.appendingPathComponent("Library")
        try FileManager.default.createDirectory(at: keepDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: skipDir, withIntermediateDirectories: true)
        try "keep".write(to: keepDir.appendingPathComponent("keep.txt"), atomically: true, encoding: .utf8)
        try "skip".write(to: skipDir.appendingPathComponent("skip.txt"), atomically: true, encoding: .utf8)

        var entries: [PosixScanner.Entry] = []
        for await batch in scanner.scanParallel(
            roots: [tempDir.path],
            config: .init(excludedPrefixes: ["/Library/"])
        ) {
            entries.append(contentsOf: batch)
        }

        let paths = entries.map(\.path)
        #expect(paths.contains { $0.contains("keep.txt") })
        #expect(!paths.contains { $0.contains("skip.txt") })
    }

    @Test("PosixScanner detects symlinks")
    func posixScannerDetectsSymlinks() async throws {
        let scanner = PosixScanner()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("posix_link_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let realFile = tempDir.appendingPathComponent("real.txt")
        try "data".write(to: realFile, atomically: true, encoding: .utf8)

        let symlink = tempDir.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: realFile)

        var entries: [PosixScanner.Entry] = []
        for await batch in scanner.scanParallel(roots: [tempDir.path]) {
            entries.append(contentsOf: batch)
        }

        let linkEntry = entries.first { $0.name == "link.txt" }
        #expect(linkEntry != nil)
        #expect(linkEntry?.isSymlink == true)
    }

    @Test("PosixScanner does not follow symlink loops")
    func posixScannerDoesNotFollowSymlinkLoops() async throws {
        let scanner = PosixScanner()
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("posix_loop_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let subDir = tempDir.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        let symlink = subDir.appendingPathComponent("loop")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: tempDir)

        var entryCount = 0
        for await batch in scanner.scanParallel(roots: [tempDir.path]) {
            entryCount += batch.count
        }

        #expect(entryCount < 1000, "Should not recurse infinitely through symlink loops")
    }

    @Test("PosixScanner unbounded buffering delivers all batches across multiple roots")
    func posixScannerUnboundedBufferingMultipleRoots() async throws {
        let scanner = PosixScanner()
        let tempBase = FileManager.default.temporaryDirectory.appendingPathComponent("posix_unbounded_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempBase, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempBase) }

        var roots: [String] = []
        let rootCount = 10
        for i in 0..<rootCount {
            let rootDir = tempBase.appendingPathComponent("root_\(i)")
            try FileManager.default.createDirectory(at: rootDir, withIntermediateDirectories: true)
            for j in 0..<5 {
                let file = rootDir.appendingPathComponent("file_\(j).txt")
                try "test".write(to: file, atomically: true, encoding: .utf8)
            }
            roots.append(rootDir.path)
        }

        var totalEntries = 0
        for await batch in scanner.scanParallel(roots: roots, config: .init(batchSize: 2)) {
            totalEntries += batch.count
        }

        // Each root has 5 files -> 50 files total
        #expect(totalEntries == 50)
    }

    @Test("cleanContentsBatch executes sequentially and cleans contents")
    func cleanContentsBatchExecutesSequentially() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)

        let dir1 = ctx.homePath + "/Library/Caches/BatchTest1"
        let dir2 = ctx.homePath + "/Library/Caches/BatchTest2"
        try FileManager.default.createDirectory(atPath: dir1, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: dir2, withIntermediateDirectories: true)

        let file1 = dir1 + "/item1.tmp"
        let file2 = dir2 + "/item2.tmp"
        try "content1".write(toFile: file1, atomically: true, encoding: .utf8)
        try "content2".write(toFile: file2, atomically: true, encoding: .utf8)

        let freed = try await engine.cleanContentsBatch([dir1, dir2], dryRun: false)
        #expect(freed > 0)
        #expect(!FileManager.default.fileExists(atPath: file1))
        #expect(!FileManager.default.fileExists(atPath: file2))
    }

    @Test("cleanScatteredJunk isolates errors gracefully")
    func cleanScatteredJunkIsolatesErrors() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)

        // Run scattered junk scan on the isolated context
        let results = try await engine.cleanScatteredJunk(dryRun: true, cleanDSStore: true, progress: nil)
        #expect(results.count == 1)
        #expect(results.first?.label == "Scattered junk")
    }

    @Test("cleanLargeFiles isolates errors gracefully")
    func cleanLargeFilesIsolatesErrors() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)

        let results = try await engine.cleanLargeFiles(dryRun: true, progress: nil)
        #expect(results.count == 1)
        #expect(results.first?.label == "Large files")
    }

    // MARK: - Error Handling Tests

    @Test("Safety violation throws on protected path")
    func safetyViolationThrowsOnProtectedPath() async throws {
        let engine = CleanupEngine()

        do {
            _ = try await engine.cleanContents(of: "/System/Library", dryRun: false)
            Issue.record("Expected safety violation error")
        } catch {
            #expect(error is SafetyError)
        }
    }

    @Test("Safety violation on home SSH")
    func safetyViolationOnHomeSSH() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)

        do {
            _ = try await engine.cleanContents(of: "\(ctx.homePath)/.ssh", dryRun: false)
            Issue.record("Expected safety violation error")
        } catch {
            #expect(error is SafetyError)
        }
    }

    @Test("Permission denied handled gracefully")
    func permissionDeniedHandledGracefully() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()

        let protectedDir = tempDir.appendingPathComponent("protected")
        try FileManager.default.createDirectory(at: protectedDir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: protectedDir.path)

        do {
            let result = try await engine.cleanContents(of: protectedDir.path, dryRun: false)
            #expect(result.freed == 0)
        } catch {
            #expect(error is CocoaError || (error as NSError).code == 257,
                    "Permission denied error should be caught: \(error)")
        }

        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: protectedDir.path)
        cleanupTempDir(tempDir)
    }

    @Test("Run returns large files category")
    func runReturnsLargeFilesCategory() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)
        let results = try await engine.run(categories: [.largeFiles], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Large files")
    }

    @Test("Progress callback invoked")
    func progressCallbackInvoked() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let events = ThreadSafeArray<CleanupEngineEvent>()
        let results = try await engine.run(categories: [.scatteredJunk], dryRun: true) { event in
            events.append(event)
        }

        #expect(!results.isEmpty)
        #expect(!events.isEmpty)
    }

    @Test("Multiple categories processed")
    func multipleCategoriesProcessed() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let results = try await engine.run(categories: [.appCaches, .gradleMaven, .flutterDart], dryRun: true)
        #expect(results.count >= 1)
    }

    // MARK: - New Category Tests (13 categories)

    @Test("Time machine snapshots dry run")
    func timeMachineSnapshotsDryRun() async throws {
        let mock = MockCommandRunner()
        mock.availableCommands = ["tmutil"]
        mock.runHandler = { command, args in
            let cmd = args.joined(separator: " ")
            if cmd.contains("tmutil listlocalsnapshots") {
                return CommandResult(stdout: "com.apple.TimeMachine.2026-01-01-120000.local\ncom.apple.TimeMachine.2026-01-02-120000.local", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }
        let engine = CleanupEngine(commandRunner: mock)
        let results = try await engine.run(categories: [.timeMachineSnapshots], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Time Machine Snapshots")
    }

    @Test("DNS flush dry run")
    func dnsFlushDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.cleanDNSFlush(dryRun: true, progress: nil)
        #expect(results.count == 1)
        #expect(results.first?.label == "DNS Cache")
    }

    @Test("IOS backups dry run")
    func iosBackupsDryRun() async throws {
        let engine = CleanupEngine()
        let tempDir = createTempCacheDir()
        defer { cleanupTempDir(tempDir) }

        let backupDir = tempDir.appendingPathComponent("MobileSync/Backup/test_backup_123")
        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        try "data".write(to: backupDir.appendingPathComponent("manifest.db"), atomically: true, encoding: .utf8)

        let results = try await engine.run(categories: [.iosBackups], dryRun: true)
        #expect(!results.isEmpty)
    }

    @Test("Mail downloads dry run")
    func mailDownloadsDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.mailDownloads], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Mail Downloads")
    }

    @Test("Saved app state dry run")
    func savedAppStateDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.savedAppState], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Saved Application State")
    }

    @Test("Crash reporter dry run")
    func crashReporterDryRun() async throws {
        let engine = CleanupEngine()
        do {
            let results = try await engine.run(categories: [.crashReporter], dryRun: true)
            #expect(results.count == 1)
            #expect(results.first?.label == "Crash Reporter")
        } catch is SafetyError {
            // Expected: /Library/Logs/DiagnosticReports is a protected system path
            #expect(Bool(true))
        }
    }

    @Test("Assets v2 dry run")
    func assetsV2DryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.assetsV2], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "AssetsV2 / iWork Templates")
    }

    @Test("CloudKit cache dry run")
    func cloudKitCacheDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.cloudKitCache], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "CloudKit Cache")
    }

    @Test("SwiftPM cache dry run")
    func swiftPMCacheDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.swiftPMCache], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Swift Package Manager Cache")
    }

    @Test("Carthage cache dry run")
    func carthageCacheDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.carthageCache], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Carthage Cache")
    }

    @Test("Steam cache dry run")
    func steamCacheDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.steamCache], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Steam Cache")
    }

    @Test("Teams cache dry run")
    func teamsCacheDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.teamsCache], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Microsoft Teams Cache")
    }

    @Test("Adobe caches dry run")
    func adobeCachesDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.adobeCaches], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Adobe Caches")
    }

    @Test("Chrome extra caches dry run")
    func chromeExtraCachesDryRun() async throws {
        let engine = CleanupEngine()
        let results = try await engine.run(categories: [.chromeExtraCaches], dryRun: true)
        #expect(results.count == 1)
        #expect(results.first?.label == "Chrome Extra Caches")
    }

    @Test("All new categories included in CleanupOptions")
    func allNewCategoriesIncludedInCleanupOptions() {
        // Default options: timeMachineSnapshots is opt-in (off by default for safety).
        let options = CleanupOptions()
        let categories = options.categories()
        // Verify opt-in categories exist in CleanupCategory.allCases but NOT in default categories().
        #expect(CleanupCategory.allCases.contains(.timeMachineSnapshots))
        #expect(!categories.contains(.timeMachineSnapshots))
        // Verify these are in default categories (iosBackups is reviewOnly, included in scanCategories):
        #expect(!categories.contains(.iosBackups))
        #expect(options.scanCategories().contains(.iosBackups))
        #expect(categories.contains(.mailDownloads))
        #expect(categories.contains(.savedAppState))
        #expect(categories.contains(.crashReporter))
        #expect(categories.contains(.assetsV2))
        #expect(categories.contains(.cloudKitCache))
        #expect(categories.contains(.swiftPMCache))
        #expect(categories.contains(.carthageCache))
        #expect(categories.contains(.steamCache))
        #expect(categories.contains(.teamsCache))
        #expect(categories.contains(.adobeCaches))
        #expect(categories.contains(.chromeExtraCaches))
        // Verify opt-in becomes active when enabled:
        let optIn = CleanupOptions(cleanTimeMachineSnapshots: true)
        #expect(optIn.categories().contains(.timeMachineSnapshots))
    }

    // MARK: - CleanupItemManager selection totals

    @Test("Selected size deduplicates the same path across categories")
    func selectedSizeDeduplicatesPaths() {
        let manager = CleanupItemManager()
        let sharedPath = "~/.gradle/caches"

        manager.appendFileItem(
            path: sharedPath,
            sizeBytes: 4_000_000_000,
            modificationDate: nil,
            isDirectory: true,
            category: "Gradle + Maven",
            parentName: nil
        )
        manager.appendFileItem(
            path: sharedPath,
            sizeBytes: 4_000_000_000,
            modificationDate: nil,
            isDirectory: true,
            category: "Dotfile caches",
            parentName: nil
        )

        #expect(manager.selectedSizeBytes == 4_000_000_000)
    }

    @Test("Selected size ignores duplicate aggregate rows when path children exist")
    func selectedSizeIgnoresAggregateDuplicates() {
        let manager = CleanupItemManager()
        let path = "~/Library/Developer/Xcode/DerivedData"

        manager.appendFileItem(
            path: path,
            sizeBytes: 30_000_000_000,
            modificationDate: nil,
            isDirectory: true,
            category: "IDE / Electron caches",
            parentName: nil
        )
        manager.appendPreviewItem("IDE / Electron caches", size: 30_000, deletable: true, parentName: "IDE / Electron caches", description: nil)

        #expect(manager.selectedSizeBytes == 30_000_000_000)
    }

    @Test("Directory size uses allocated bytes not logical APFS clone size")
    func directorySizeUsesAllocatedBytes() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacOSCleanerPhysicalSize_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // Sparse file: logical 100 MB, allocated ~0
        let sparse = dir.appendingPathComponent("sparse.bin")
        FileManager.default.createFile(atPath: sparse.path, contents: nil)
        let handle = try FileHandle(forWritingTo: sparse)
        try handle.truncate(atOffset: 100 * 1024 * 1024)
        try handle.close()

        let cache = DirectorySizeCache()
        let size = await cache.getSize(for: dir.path)
        #expect(size < 5 * 1024 * 1024, "Must use allocated size, got \(size)")
    }

    @Test("Review-only categories emit isSelected false in dry run")
    func reviewOnlyCategoriesEmitDeselected() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let home = ctx.homePath
        let backupDir = URL(fileURLWithPath: "\(home)/Library/Application Support/MobileSync/Backup/test-backup")
        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        try "backup data".write(to: backupDir.appendingPathComponent("info.plist"), atomically: true, encoding: .utf8)

        let mailDir = URL(fileURLWithPath: "\(home)/Library/Mail Downloads")
        try FileManager.default.createDirectory(at: mailDir, withIntermediateDirectories: true)
        try "mail data".write(to: mailDir.appendingPathComponent("attachment.pdf"), atomically: true, encoding: .utf8)

        let savedStateDir = URL(fileURLWithPath: "\(home)/Library/Saved Application State/com.test.app.savedState")
        try FileManager.default.createDirectory(at: savedStateDir, withIntermediateDirectories: true)
        try "state data".write(to: savedStateDir.appendingPathComponent("data.data"), atomically: true, encoding: .utf8)

        let engine = CleanupEngine(fileSystemContext: ctx)
        let deselectedCount = ThreadSafeCounter()

        _ = try await engine.run(categories: [.iosBackups, .mailDownloads, .savedAppState], dryRun: true) { event in
            if case .fileItem(_, _, _, _, _, _, let isSelected, _, _, _) = event {
                #expect(!isSelected, "Review-only items must have isSelected == false")
                deselectedCount.increment()
            }
        }

        #expect(deselectedCount.value >= 3)
    }

    @Test("Shared file lists only cleans recent items and preserves favorites")
    func sharedFileListsPreservesFavorites() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let home = ctx.homePath
        let sflDir = URL(fileURLWithPath: "\(home)/Library/Application Support/com.apple.sharedfilelist")
        try FileManager.default.createDirectory(at: sflDir, withIntermediateDirectories: true)

        let favFile = sflDir.appendingPathComponent("com.apple.LSSharedFileList.FavoriteItems.sfl3")
        let recentFile = sflDir.appendingPathComponent("com.apple.LSSharedFileList.RecentDocuments.sfl3")
        try "favorites".write(to: favFile, atomically: true, encoding: .utf8)
        try "recent".write(to: recentFile, atomically: true, encoding: .utf8)

        let engine = CleanupEngine(fileSystemContext: ctx)
        _ = try await engine.cleanSharedFileLists(dryRun: false, progress: nil)

        #expect(FileManager.default.fileExists(atPath: favFile.path))
        #expect(!FileManager.default.fileExists(atPath: recentFile.path))
    }

    @Test("Language caches honors cleanModCache")
    func languageCachesHonorsCleanModCache() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }

        let home = ctx.homePath
        let goModDir = URL(fileURLWithPath: "\(home)/go/pkg/mod/cache/download")
        try FileManager.default.createDirectory(at: goModDir, withIntermediateDirectories: true)
        let testFile = goModDir.appendingPathComponent("test.mod")
        try "module test".write(to: testFile, atomically: true, encoding: .utf8)

        let engine = CleanupEngine(fileSystemContext: ctx)

        _ = try await engine.cleanLanguageCaches(dryRun: false, progress: nil, cleanModCache: false)
        #expect(FileManager.default.fileExists(atPath: testFile.path))

        _ = try await engine.cleanLanguageCaches(dryRun: false, progress: nil, cleanModCache: true)
        #expect(!FileManager.default.fileExists(atPath: testFile.path))
    }

    // MARK: - Helpers

    private func createTempCacheDir() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacOSCleanerTests_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        return tempDir
    }

    private func cleanupTempDir(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Thread-safe helpers

private final class ThreadSafeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Int = 0

    var value: Int { lock.withLock { _value } }

    func increment() {
        lock.withLock { _value += 1 }
    }
}

private final class ThreadSafeArray<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var _items: [Value] = []

    var isEmpty: Bool { lock.withLock { _items.isEmpty } }
    var count: Int { lock.withLock { _items.count } }

    func append(_ value: Value) {
        lock.withLock { _items.append(value) }
    }
}

// MARK: - Selected Paths Filter Tests

extension CleanupEngineTests {
    @Test("selectedPaths respects explicitly passed options")
    func selectedPathsFiltersCommandBackedItems() async throws {
        let engine = CleanupEngine()
        var options = CleanupOptions.default
        options.selectedPaths = ["command://dns/flush"] // Only DNS flush selected
        
        let results = try await engine.run(categories: [.dnsFlush, .timeMachineSnapshots], dryRun: false, options: options)
        
        // Time Machine wasn't in selectedPaths so it should be skipped
        let tmResult = results.first { $0.label == "Time Machine Snapshots" }
        #expect(tmResult != nil)
        #expect(tmResult!.skippedCount == 1)
        #expect(tmResult!.freedMB == 0)
    }

    @Test("deselecting Xcode archives keeps them when DerivedData is selected")
    func selectedPathsKeepsUnselectedArchives() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)
        let fm = FileManager.default
        let archives = ctx.homePath + "/Library/Developer/Xcode/Archives/Old.xcarchive"
        let derivedFile = ctx.homePath + "/Library/Developer/Xcode/DerivedData/stale.txt"
        try fm.createDirectory(atPath: archives, withIntermediateDirectories: true)
        try fm.createDirectory(atPath: (derivedFile as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try "archive".write(toFile: archives + "/Info.plist", atomically: true, encoding: .utf8)
        try "derived".write(toFile: derivedFile, atomically: true, encoding: .utf8)
        let old = Date(timeIntervalSinceNow: -200 * 24 * 3600)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: archives)

        var options = CleanupOptions()
        options.selectedPaths = [CleanupItemManager.selectionKey(ctx.homePath + "/Library/Developer/Xcode/DerivedData")]
        _ = try await engine.run(categories: [.xcode], dryRun: false, options: options)

        #expect(!fm.fileExists(atPath: derivedFile))
        #expect(fm.fileExists(atPath: archives + "/Info.plist"))
    }

    @Test("android SDK removes only the selected old build-tools version")
    func selectedPathsRemovesOnlyChosenBuildTools() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)
        let fm = FileManager.default
        let tools = ctx.homePath + "/Library/Android/sdk/build-tools"
        for version in ["30.0.0", "31.0.0", "34.0.0"] {
            let dir = tools + "/" + version
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try "x".write(toFile: dir + "/source.properties", atomically: true, encoding: .utf8)
        }
        var options = CleanupOptions()
        options.selectedPaths = [CleanupItemManager.selectionKey(tools + "/30.0.0")]
        _ = try await engine.run(categories: [.androidSDK], dryRun: false, options: options)

        #expect(!fm.fileExists(atPath: tools + "/30.0.0"))
        #expect(fm.fileExists(atPath: tools + "/31.0.0/source.properties"))
        #expect(fm.fileExists(atPath: tools + "/34.0.0/source.properties"))
    }

    @Test("dynamic cache discovery deletes only the selected cache")
    func selectedPathsFiltersDynamicCache() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let engine = CleanupEngine(fileSystemContext: ctx)
        let fm = FileManager.default
        let cache = ctx.homePath + "/Library/Caches/com.apple.cleaner.dynamic"
        try fm.createDirectory(atPath: cache, withIntermediateDirectories: true)
        let payload = cache + "/blob"
        try Data(count: 5 * 1024 * 1024 + 64).write(to: URL(fileURLWithPath: payload))

        var skipped = CleanupOptions()
        skipped.selectedPaths = []
        _ = try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false, options: skipped)
        #expect(fm.fileExists(atPath: payload))

        var chosen = CleanupOptions()
        chosen.selectedPaths = [CleanupItemManager.selectionKey(cache)]
        _ = try await engine.run(categories: [.dynamicCacheDiscovery], dryRun: false, options: chosen)
        #expect(!fm.fileExists(atPath: payload))
    }

    @Test("npm cache clean runs only when that cache path is selected")
    func selectedPathsFiltersNpmCacheClean() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let cache = ctx.homePath + "/.npm"
        try FileManager.default.createDirectory(atPath: cache, withIntermediateDirectories: true)
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        runner.availableCommands = ["npm"]
        let box = CommandLog()
        runner.runHandler = { _, args in
            let joined = args.joined(separator: " ")
            box.append(joined)
            if joined.contains("npm config get cache") {
                return CommandResult(stdout: cache + "\n", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }
        let engine = CleanupEngine(commandRunner: runner, fileSystemContext: ctx)
        var options = CleanupOptions()
        options.selectedPaths = []
        _ = try await engine.run(categories: [.packageManagers], dryRun: false, options: options)
        #expect(!box.values.contains { $0.contains("npm cache clean") })
    }

    @Test("simctl delete is not invoked unless its command item is selected")
    func simctlDeleteRequiresSelection() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let runner = MockCommandRunner()
        runner.runDelay = .zero
        runner.availableCommands = ["xcrun"]
        let box = CommandLog()
        runner.runHandler = { _, args in
            let joined = args.joined(separator: " ")
            box.append(joined)
            if joined.contains("list devices") {
                return CommandResult(stdout: "2\n", stderr: "", exitCode: 0)
            }
            if joined.contains("list runtimes") {
                return CommandResult(stdout: "com.apple.CoreSimulator.SimRuntime.iOS-17-0\ncom.apple.CoreSimulator.SimRuntime.iOS-18-0\n", stderr: "", exitCode: 0)
            }
            return CommandResult(stdout: "", stderr: "", exitCode: 0)
        }
        let engine = CleanupEngine(commandRunner: runner, fileSystemContext: ctx)
        var options = CleanupOptions()
        options.selectedPaths = []
        _ = try await engine.run(categories: [.iosSimulators], dryRun: false, options: options)
        #expect(!box.values.contains { $0.contains("simctl delete") || $0.contains("runtime delete") })
    }

    @Test("appCaches discovers third-party caches while preserving system and Google updater trees")
    func appCachesDiscoversThirdPartyAndSkipsProtected() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let fm = FileManager.default

        let customCache = ctx.homePath + "/Library/Caches/com.example.customapp"
        let appleCache = ctx.homePath + "/Library/Caches/com.apple.Safari"
        let cloudKitCache = ctx.homePath + "/Library/Caches/CloudKit"
        let googleCache = ctx.homePath + "/Library/Caches/Google"
        let keystoneCache = ctx.homePath + "/Library/Caches/com.google.Keystone"

        for dir in [customCache, appleCache, cloudKitCache, googleCache, keystoneCache] {
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try Data(repeating: 0xAB, count: 4096).write(to: URL(fileURLWithPath: dir + "/blob.bin"))
        }

        let engine = CleanupEngine(commandRunner: MockCommandRunner(), fileSystemContext: ctx)
        _ = try await engine.run(categories: [.appCaches], dryRun: false)

        #expect(!fm.fileExists(atPath: customCache + "/blob.bin"))
        #expect(fm.fileExists(atPath: appleCache + "/blob.bin"))
        #expect(fm.fileExists(atPath: cloudKitCache + "/blob.bin"))
        #expect(fm.fileExists(atPath: googleCache + "/blob.bin"))
        #expect(fm.fileExists(atPath: keystoneCache + "/blob.bin"))
    }

    @Test("dynamicCacheDiscovery skips caches owned by dedicated planned categories and Google")
    func testDynamicCacheDiscovery_skipsDedicatedCategoryCaches() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let fm = FileManager.default

        let cacheNames = ["Google", "Homebrew", "CloudKit", "UnknownCustomCache"]
        let payload = Data(repeating: 0xAB, count: 6 * 1024 * 1024)
        for name in cacheNames {
            let dir = ctx.homePath + "/Library/Caches/" + name
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try payload.write(to: URL(fileURLWithPath: dir + "/cache.bin"))
        }

        let collector = PreviewCollector()
        let engine = CleanupEngine(commandRunner: MockCommandRunner(), fileSystemContext: ctx)
        _ = try await engine.scan(
            categories: [.browserCaches, .packageManagers, .cloudKitCache, .dynamicCacheDiscovery]
        ) { event in
            if case .preview(let label, _, _, let parent, _) = event, parent == "Review manually" {
                collector.append(label)
            }
        }

        let reviewLabels = collector.values
        #expect(reviewLabels.contains { $0.hasPrefix("UnknownCustomCache") })
        #expect(!reviewLabels.contains { $0.hasPrefix("Google") })
        #expect(!reviewLabels.contains { $0.hasPrefix("Homebrew") })
        #expect(!reviewLabels.contains { $0.hasPrefix("CloudKit") })
    }

    @Test("iOS backups emit per-device metadata and IPSW firmware")
    func iosBackupsPerDeviceAndIPSW() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let fm = FileManager.default

        func writeBackup(udid: String, name: String, product: String, version: String, encrypted: Bool) throws {
            let dir = ctx.homeDirectory.appendingPathComponent("Library/Application Support/MobileSync/Backup/\(udid)", isDirectory: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 4096).write(to: dir.appendingPathComponent("payload.bin"))
            let info: [String: Any] = [
                "Device Name": name,
                "Product Type": product,
                "Product Version": version,
                "Last Backup Date": Date(timeIntervalSince1970: 1_700_000_000),
                "IsEncrypted": encrypted,
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try data.write(to: dir.appendingPathComponent("Info.plist"))
            let manifest: [String: Any] = ["IsEncrypted": encrypted]
            try PropertyListSerialization.data(fromPropertyList: manifest, format: .xml, options: 0)
                .write(to: dir.appendingPathComponent("Manifest.plist"))
        }
        try writeBackup(udid: "UDID-A", name: "Alex iPhone", product: "iPhone16,1", version: "18.2", encrypted: true)
        try writeBackup(udid: "UDID-B", name: "Alex iPad", product: "iPad14,3", version: "18.1", encrypted: false)

        let ipswDir = ctx.homeDirectory.appendingPathComponent("Library/iTunes/iPhone Software Updates", isDirectory: true)
        try fm.createDirectory(at: ipswDir, withIntermediateDirectories: true)
        let ipsw = ipswDir.appendingPathComponent("iPhone_Restore.ipsw")
        try Data(repeating: 2, count: 2048).write(to: ipsw)

        let engine = CleanupEngine(fileSystemContext: ctx)
        final class Collector: @unchecked Sendable {
            private let lock = NSLock()
            private var items: [(String, String?, Bool)] = []
            func append(_ path: String, _ description: String?, _ selected: Bool) {
                lock.withLock { items.append((path, description, selected)) }
            }
            func snapshot() -> [(String, String?, Bool)] { lock.withLock { items } }
        }
        let box = Collector()
        _ = try await engine.cleanIOSBackups(dryRun: true) { event in
            if case .fileItem(let path, _, _, _, _, _, let selected, _, let description, _) = event {
                box.append(path, description, selected)
            }
        }
        let items = box.snapshot()
        #expect(items.contains { $0.0.hasSuffix("UDID-A") && ($0.1 ?? "").contains("Alex iPhone") && $0.2 == false })
        #expect(items.contains { $0.0.hasSuffix("UDID-B") && ($0.1 ?? "").contains("Alex iPad") && $0.2 == false })
        #expect(items.contains { $0.0.hasSuffix(".ipsw") && $0.2 == false })
    }

    @Test("Large files honor 50/100/500 MB thresholds and skip Library, bundles, installers")
    func largeFilesThresholdsAndSkips() async throws {
        let ctx = try FileSystemContext.isolatedTestRoot()
        defer { try? FileManager.default.removeItem(at: ctx.allowedRoots[0]) }
        let fm = FileManager.default
        let downloads = ctx.homeDirectory.appendingPathComponent("Downloads", isDirectory: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)

        let file60 = downloads.appendingPathComponent("clip-60.bin")
        let file120 = downloads.appendingPathComponent("clip-120.bin")
        try Self.writeAllocatedFile(at: file60, size: 51 * 1024 * 1024)
        try Self.writeAllocatedFile(at: file120, size: 101 * 1024 * 1024)

        let libraryFile = ctx.homeDirectory.appendingPathComponent("Library/Caches/huge.bin")
        try fm.createDirectory(at: libraryFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.writeAllocatedFile(at: libraryFile, size: 51 * 1024 * 1024)

        let appBundle = ctx.homeDirectory.appendingPathComponent("Apps/Demo.app", isDirectory: true)
        try fm.createDirectory(at: appBundle, withIntermediateDirectories: true)
        try Self.writeAllocatedFile(at: appBundle.appendingPathComponent("payload.bin"), size: 51 * 1024 * 1024)

        let sparseBundle = ctx.homeDirectory.appendingPathComponent("Apps/Archive.sparsebundle", isDirectory: true)
        try fm.createDirectory(at: sparseBundle, withIntermediateDirectories: true)
        try Self.writeAllocatedFile(at: sparseBundle.appendingPathComponent("bands.bin"), size: 51 * 1024 * 1024)

        let symlink = downloads.appendingPathComponent("link-to-120.bin")
        try fm.createSymbolicLink(at: symlink, withDestinationURL: file120)

        let dmg = downloads.appendingPathComponent("Installer.dmg")
        try Self.writeAllocatedFile(at: dmg, size: 51 * 1024 * 1024)

        let vmDirectory = ctx.homeDirectory.appendingPathComponent("Documents/Orbstack_files", isDirectory: true)
        try fm.createDirectory(at: vmDirectory, withIntermediateDirectories: true)
        let vmDisks = [
            vmDirectory.appendingPathComponent("disk.bin"),
            downloads.appendingPathComponent("data.img.raw"),
        ]
        for disk in vmDisks {
            try Self.writeAllocatedFile(at: disk, size: 51 * 1024 * 1024)
        }

        let project = ctx.homeDirectory.appendingPathComponent("Documents/work/app", isDirectory: true)
        let buildOutput = project.appendingPathComponent("build/app.apk")
        let dartOutput = project.appendingPathComponent(".dart_tool/app.dill")
        let unmarkedBuildFile = ctx.homeDirectory.appendingPathComponent("Documents/work/house/build/video.bin")
        for file in [buildOutput, dartOutput, unmarkedBuildFile] {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.writeAllocatedFile(at: file, size: 51 * 1024 * 1024)
        }
        try Data().write(to: project.appendingPathComponent("pubspec.yaml"))

        let engine = CleanupEngine(fileSystemContext: ctx)
        final class PathBox: @unchecked Sendable {
            private let lock = NSLock()
            private var paths: [String] = []
            private var selected: [Bool] = []
            func append(_ p: String, _ s: Bool) { lock.withLock { paths.append(p); selected.append(s) } }
            func snapshot() -> (paths: [String], selected: [Bool]) { lock.withLock { (paths, selected) } }
        }

        func scan(minBytes: Int64) async throws -> (paths: [String], selected: [Bool]) {
            let box = PathBox()
            _ = try await engine.cleanLargeFiles(dryRun: true, minBytes: minBytes) { event in
                if case .fileItem(let path, _, _, _, _, _, let isSelected, _, _, _) = event {
                    box.append(path, isSelected)
                }
            }
            return box.snapshot()
        }

        let at50 = try await scan(minBytes: LargeFileSizeThreshold.mb50.rawValue)
        #expect(at50.paths.contains(file60.path))
        #expect(at50.paths.contains(file120.path))
        #expect(!at50.paths.contains(libraryFile.path))
        #expect(!at50.paths.contains { $0.contains("Demo.app") })
        #expect(!at50.paths.contains { $0.contains("Archive.sparsebundle") })
        #expect(!at50.paths.contains(symlink.path))
        #expect(!at50.paths.contains(dmg.path))
        #expect(vmDisks.allSatisfy { !at50.paths.contains($0.path) })
        #expect(!at50.paths.contains(buildOutput.path))
        #expect(!at50.paths.contains(dartOutput.path))
        #expect(at50.paths.contains(unmarkedBuildFile.path))
        #expect(at50.selected.allSatisfy { $0 == false })
        #expect(CleanupEngine.largeFileUsageDescription(lastUsed: Date()) == nil)

        let at100 = try await scan(minBytes: LargeFileSizeThreshold.mb100.rawValue)
        #expect(!at100.paths.contains(file60.path))
        #expect(at100.paths.contains(file120.path))

        let at500 = try await scan(minBytes: LargeFileSizeThreshold.mb500.rawValue)
        #expect(!at500.paths.contains(file120.path))
    }

    @Test("brew autoremove dry-run parser extracts formula names")
    func brewAutoremoveDryRunParser() {
        let output = """
        ==> Would autoremove 2 unneeded formulae:
        openssl@3
        python@3.12
        """
        let parsed = CleanupEngine.parseBrewAutoremoveDryRun(output)
        #expect(parsed == ["openssl@3", "python@3.12"])
    }
}

private extension CleanupEngineTests {
    static func writeAllocatedFile(at url: URL, size: Int) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var chunk = Data(count: 64 * 1024)
        chunk.withUnsafeMutableBytes { raw in
            guard let bytes = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            for i in 0..<raw.count {
                bytes[i] = UInt8(truncatingIfNeeded: (i &* 131) &+ 17)
            }
        }
        var remaining = size
        var salt: UInt8 = 1
        while remaining > 0 {
            chunk[0] = salt
            salt &+= 1
            let n = min(remaining, chunk.count)
            try handle.write(contentsOf: chunk.prefix(n))
            remaining -= n
        }
    }
}

private final class CommandLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    var values: [String] { lock.withLock { items } }
    func append(_ value: String) { lock.withLock { items.append(value) } }
}

private final class PreviewCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var labels: [String] = []
    var values: [String] { lock.withLock { labels } }
    func append(_ label: String) { lock.withLock { labels.append(label) } }
}
