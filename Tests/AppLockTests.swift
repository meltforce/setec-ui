import LocalAuthentication
import XCTest

/// `AppLock` is compiled into this bundle; the Mac app does not have it.
@MainActor
final class AppLockTests: XCTestCase {
    private var defaults: UserDefaults!
    private var time = ContinuousClock.Instant.now
    private var attempts = 0
    private var refusal: Error?

    override func setUp() async throws {
        let suite = "AppLockTests"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        attempts = 0
        refusal = nil
    }

    private func makeLock(isEnabled: Bool = true) -> AppLock {
        AppLock(
            isEnabled: isEnabled,
            defaults: defaults,
            now: { self.time },
            authenticate: { _ in
                self.attempts += 1
                if let refusal = self.refusal {
                    throw refusal
                }
            }
        )
    }

    private func leave(_ lock: AppLock, for seconds: Int) {
        lock.willResignActive()
        lock.didEnterBackground()
        time = time.advanced(by: .seconds(seconds))
        lock.willEnterForeground()
    }

    func testTheAppStartsLockedAndAsksOnce() async {
        let lock = makeLock()
        XCTAssertTrue(lock.isLocked && lock.coversContent)
        await lock.didBecomeActive()
        XCTAssertFalse(lock.isLocked || lock.coversContent)
        XCTAssertEqual(attempts, 1)
    }

    /// The system's sheet takes the app out of front and back, so asking on
    /// every return would never end.
    func testARefusalKeepsTheLockAndDoesNotAskAgainByItself() async {
        refusal = LAError(.userCancel)
        let lock = makeLock()
        await lock.didBecomeActive()
        lock.willResignActive()
        await lock.didBecomeActive()
        XCTAssertTrue(lock.isLocked && lock.coversContent)
        XCTAssertEqual(attempts, 1)
        XCTAssertNil(lock.problem, "a cancelled attempt is no problem to report")
        refusal = nil
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)
    }

    func testAnIPhoneWithoutAPasscodeStaysLockedAndSaysWhy() async {
        refusal = LAError(.passcodeNotSet)
        let lock = makeLock()
        await lock.didBecomeActive()
        XCTAssertTrue(lock.isLocked)
        XCTAssertNotNil(lock.problem)
    }

    func testTheContentIsCoveredWheneverTheAppIsNotInFront() async {
        let lock = makeLock()
        await lock.didBecomeActive()
        lock.willResignActive()
        XCTAssertTrue(lock.coversContent)
        XCTAssertFalse(lock.isLocked)
        await lock.didBecomeActive()
        XCTAssertFalse(lock.coversContent)
    }

    func testItLocksAgainAfterAMinuteInTheBackground() async {
        let lock = makeLock()
        await lock.didBecomeActive()
        leave(lock, for: 59)
        XCTAssertFalse(lock.isLocked)
        await lock.didBecomeActive()
        leave(lock, for: 60)
        XCTAssertTrue(lock.isLocked)
        await lock.didBecomeActive()
        XCTAssertFalse(lock.isLocked)
        XCTAssertEqual(attempts, 2)
    }

    func testTheGracePeriodIsKeptAndApplies() async {
        makeLock().grace = .none
        let lock = makeLock()
        XCTAssertEqual(lock.grace, .none)
        await lock.didBecomeActive()
        leave(lock, for: 0)
        XCTAssertTrue(lock.isLocked)
    }

    func testAConfirmationAsksAgainAndARefusalDeniesIt() async {
        let lock = makeLock()
        let whileLocked = await lock.confirm("Delete a/b")
        XCTAssertFalse(whileLocked)
        XCTAssertEqual(attempts, 0, "the lock comes first")
        await lock.didBecomeActive()
        let granted = await lock.confirm("Delete a/b")
        XCTAssertTrue(granted)
        XCTAssertEqual(attempts, 2)
        refusal = LAError(.userCancel)
        let refused = await lock.confirm("Delete a/b")
        XCTAssertFalse(refused)
        XCTAssertFalse(lock.isLocked)
    }

    func testTheDemoIsNeverLockedButStillCovered() {
        let lock = makeLock(isEnabled: false)
        XCTAssertFalse(lock.coversContent)
        lock.willResignActive()
        XCTAssertTrue(lock.coversContent)
        leave(lock, for: 3600)
        XCTAssertFalse(lock.isLocked)
    }
}
