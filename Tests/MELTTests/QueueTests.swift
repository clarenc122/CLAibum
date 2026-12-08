import XCTest
@testable import MELT
final class QueueTests: XCTestCase {
    func testEndDoesNotWrapWithoutRepeat() {
        var q = QueueState(ids: ["a", "b"])
        XCTAssertEqual(q.advance(), "b")
        XCTAssertNil(q.advance())
        XCTAssertEqual(q.index, 1)
    }
    func testRepeatAllWraps() {
        var q = QueueState(ids: ["a", "b"], index: 1, repeatMode: .all)
        XCTAssertEqual(q.advance(), "a")
    }
    func testRepeatOneKeepsCurrent() {
        var q = QueueState(ids: ["a", "b"], index: 1, repeatMode: .one)
        XCTAssertEqual(q.advance(), "b")
    }
    func testEmptyQueue() {
        var q = QueueState(); XCTAssertNil(q.advance())
    }
    func testProvidersDoNotClaimUnimplementedLogin() {
        for p in MusicProvider.all { XCTAssertFalse(p.capabilities.qr); XCTAssertFalse(p.capabilities.cookie) }
        XCTAssertTrue(MusicProvider.all.last!.capabilities.playback)
    }
}
