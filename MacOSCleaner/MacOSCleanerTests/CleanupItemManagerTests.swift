import Foundation
import Testing
@testable import MacOSCleaner

@Suite("CleanupItemManager")
struct CleanupItemManagerTests {
    
    @Test("appendFileItem keeps isCommandBacked and size constraints")
    func testAppendFileItemIsCommandBacked() async {
        let manager = CleanupItemManager()
        
        manager.appendFileItem(
            path: "command://dns/flush",
            sizeBytes: 15 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: false,
            category: "DNS Cache",
            parentName: nil,
            isSelected: true,
            isCommandBacked: true
        )
        
        #expect(manager.items.count == 1)
        let rootItem = manager.items[0]
        #expect(rootItem.children.count == 1)
        
        let child = rootItem.children[0]
        #expect(child.isCommandBacked == true)
        #expect(child.sizeMB == 15) // no max(1, size) minimum for command backed 
        #expect(child.path == "command://dns/flush")
    }
    
    @Test("allSelectedPaths returns correct selected items including command backed")
    func testAllSelectedPaths() async {
        let manager = CleanupItemManager()
        
        manager.appendFileItem(
            path: "/Users/alex/Cache1",
            sizeBytes: 1000,
            modificationDate: nil,
            isDirectory: true,
            category: "Caches",
            parentName: nil,
            isSelected: true
        )
        
        manager.appendFileItem(
            path: "command://dns/flush",
            sizeBytes: 2000,
            modificationDate: nil,
            isDirectory: false,
            category: "DNS Cache",
            parentName: nil,
            isSelected: false,
            isCommandBacked: true
        )
        
        let selected = manager.allSelectedPaths()
        #expect(selected.contains("/Users/alex/Cache1"))
        #expect(!selected.contains("command://dns/flush"))
        
        // toggle selection
        manager.setSelection(underParentLabel: "DNS Cache", isSelected: true)
        
        let selectedAfterToggle = manager.allSelectedPaths()
        #expect(selectedAfterToggle.contains("/Users/alex/Cache1"))
        #expect(selectedAfterToggle.contains("command://dns/flush"))
    }
    
    @Test("selectedCleanupCategories filters correctly")
    func testSelectedCleanupCategories() async {
        let manager = CleanupItemManager()
        manager.appendFileItem(
            path: "/Test/Cache",
            sizeBytes: 10 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: true,
            category: CleanupCategory.localizedGroupTitle(for: "user_logs"),
            parentName: nil,
            isSelected: true
        )
        
        let all: [CleanupCategory] = [.appCaches, .userLogs, .systemCaches]
        let selected = manager.selectedCleanupCategories(from: all)
        
        #expect(selected.contains(.userLogs))
        #expect(!selected.contains(.appCaches))
    }

    @Test("Select All skips userData and keeps safe caches")
    func testSelectAllSkipsUserData() async {
        let manager = CleanupItemManager()
        manager.appendFileItem(
            path: "/Users/alex/Library/Caches/com.example.app",
            sizeBytes: 10 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: true,
            category: "App caches",
            parentName: nil,
            isSelected: false
        )
        manager.appendFileItem(
            path: "/Users/alex/Library/Application Support/MobileSync/Backup/device-a",
            sizeBytes: 50 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: true,
            category: "iOS Backups",
            parentName: "iOS Backups",
            isSelected: false
        )
        manager.appendFileItem(
            path: "/Users/alex/Downloads/movie.mkv",
            sizeBytes: 200 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: false,
            category: "Large files",
            parentName: "Large files",
            isSelected: false
        )

        manager.updateAllSelection(isSelected: true)
        let selected = manager.allSelectedPaths()
        #expect(selected.contains("/Users/alex/Library/Caches/com.example.app"))
        #expect(!selected.contains("/Users/alex/Library/Application Support/MobileSync/Backup/device-a"))
        #expect(!selected.contains("/Users/alex/Downloads/movie.mkv"))

        manager.updateAllSelection(isSelected: false)
        #expect(manager.allSelectedPaths().isEmpty)
    }

    @Test("iOS Backups parent click does not select every device")
    func testIOSBackupsParentDoesNotMassSelect() async {
        let manager = CleanupItemManager()
        manager.appendFileItem(
            path: "/tmp/Backup/device-a",
            sizeBytes: 10,
            modificationDate: nil,
            isDirectory: true,
            category: "iOS Backups",
            parentName: "iOS Backups",
            isSelected: false
        )
        manager.appendFileItem(
            path: "/tmp/Backup/device-b",
            sizeBytes: 10,
            modificationDate: nil,
            isDirectory: true,
            category: "iOS Backups",
            parentName: "iOS Backups",
            isSelected: false
        )
        let parent = manager.items.first { $0.label == "iOS Backups" }!
        manager.toggleSelection(for: parent.id)
        #expect(manager.allSelectedPaths().isEmpty)

        manager.toggleSelection(for: parent.children[0].id)
        #expect(manager.allSelectedPaths().contains("/tmp/Backup/device-a"))
        manager.toggleSelection(for: parent.id)
        #expect(manager.allSelectedPaths().isEmpty)
    }

    @Test("Select All and iOS Backups guard work under non-English locale")
    func testLocalizedUserDataAndIOSBackupsGuard() {
        LanguageManager.testingLock.lock()
        defer { LanguageManager.testingLock.unlock() }
        let previousLanguage = LanguageManager.shared.currentLanguage
        LanguageManager.shared.setLanguage(.russian)
        defer { LanguageManager.shared.setLanguage(previousLanguage) }

        let largeTitle = CleanupCategory.largeFiles.localizedTitle
        let iosTitle = CleanupCategory.iosBackups.localizedTitle
        let tmTitle = CleanupCategory.timeMachineSnapshots.localizedTitle
        let cachesTitle = CleanupCategory.appCaches.localizedTitle

        let manager = CleanupItemManager()
        manager.appendFileItem(
            path: "/Users/alex/Library/Caches/com.example.app",
            sizeBytes: 10 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: true,
            category: cachesTitle,
            parentName: cachesTitle,
            isSelected: false
        )
        manager.appendFileItem(
            path: "/Users/alex/Movies/clip.mp4",
            sizeBytes: 200 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: false,
            category: largeTitle,
            parentName: largeTitle,
            isSelected: false
        )
        manager.appendFileItem(
            path: "/tmp/Backup/device-ru-1",
            sizeBytes: 50 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: true,
            category: iosTitle,
            parentName: iosTitle,
            isSelected: false
        )
        manager.appendFileItem(
            path: "command://tm-snapshot/1",
            sizeBytes: 100 * 1024 * 1024,
            modificationDate: nil,
            isDirectory: false,
            category: tmTitle,
            parentName: tmTitle,
            isSelected: false,
            isCommandBacked: true
        )

        manager.updateAllSelection(isSelected: true)
        let selected = manager.allSelectedPaths()
        #expect(selected.contains("/Users/alex/Library/Caches/com.example.app"))
        #expect(!selected.contains("/Users/alex/Movies/clip.mp4"))
        #expect(!selected.contains("/tmp/Backup/device-ru-1"))
        #expect(!selected.contains("command://tm-snapshot/1"))

        let parent = manager.items.first { $0.label == iosTitle }!
        manager.toggleSelection(for: parent.id)
        #expect(!manager.allSelectedPaths().contains("/tmp/Backup/device-ru-1"))

        let largeParent = manager.items.first { $0.label == largeTitle }!
        manager.toggleSelection(for: largeParent.id)
        #expect(!manager.allSelectedPaths().contains("/Users/alex/Movies/clip.mp4"))
        manager.toggleSelection(for: largeParent.children[0].id)
        #expect(manager.allSelectedPaths().contains("/Users/alex/Movies/clip.mp4"))
    }
}
