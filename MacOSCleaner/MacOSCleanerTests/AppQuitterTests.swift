import XCTest
@testable import MacOSCleaner

@MainActor
final class AppQuitterTests: XCTestCase {
    private final class FakeApp {
        var terminated = false
        var terminateCount = 0
        var closesOnTerminate = true

        func handle(name: String = "Fake") -> AppQuitter.Handle {
            AppQuitter.Handle(
                name: name,
                terminate: {
                    self.terminateCount += 1
                    if self.closesOnTerminate { self.terminated = true }
                    return true
                },
                isTerminated: { self.terminated }
            )
        }
    }

    func testGracefulQuitReportsNothingRunning() async {
        let app = FakeApp()
        let outcome = await AppQuitter.quit(
            [app.handle()],
            gracefulTimeout: .milliseconds(200),
            pollInterval: .milliseconds(20)
        )
        XCTAssertEqual(app.terminateCount, 1)
        XCTAssertTrue(outcome.stillRunning.isEmpty)
    }

    func testAppWithUnsavedWorkIsReportedNotKilled() async {
        let app = FakeApp()
        app.closesOnTerminate = false
        let outcome = await AppQuitter.quit(
            [app.handle(name: "Stuck")],
            gracefulTimeout: .milliseconds(40),
            pollInterval: .milliseconds(10)
        )
        XCTAssertEqual(app.terminateCount, 1)
        XCTAssertFalse(app.terminated)
        XCTAssertEqual(outcome.stillRunning, ["Stuck"])
    }

    func testCancelDuringGracefulWaitReportsStillRunning() async {
        let app = FakeApp()
        app.closesOnTerminate = false
        let task = Task { @MainActor in
            await AppQuitter.quit(
                [app.handle()],
                gracefulTimeout: .seconds(30),
                pollInterval: .milliseconds(20)
            )
        }
        for _ in 0..<100 where app.terminateCount == 0 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        task.cancel()
        let outcome = await task.value
        XCTAssertEqual(app.terminateCount, 1)
        XCTAssertEqual(outcome.stillRunning, ["Fake"])
    }
}
