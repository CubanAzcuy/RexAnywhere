import CoreRex
import XCTest

final class EmptiedSessionTests: XCTestCase {
    func testASessionIsEmptyOnlyWithNoBlockOfAnyKind() {
        func view(_ layers: JSONValue) -> JSONValue { ["session_id": "s", "windows": [["window_id": "w", "layers": layers]]] }
        XCTAssertTrue(RexSnapshot.holdsNothing(["session_id": "s", "windows": []], but: "b"))
        XCTAssertTrue(RexSnapshot.holdsNothing(view([["blocks": []]]), but: "b"))
        XCTAssertTrue(RexSnapshot.holdsNothing(view([["blocks": [["block_id": "b"]]]]), but: "b"), "the closed one, still listed")
        XCTAssertFalse(RexSnapshot.holdsNothing(view([["blocks": []], ["state": "minimized", "blocks": [["block_id": "c"]]]]), but: "b"))
        XCTAssertFalse(RexSnapshot.holdsNothing(view([["blocks": [["block_id": "t", "creator_name": "com.superlogical.tunnel"]]]]), but: "b"))
        XCTAssertFalse(RexSnapshot.holdsNothing([:], but: "b"))
        XCTAssertTrue(RexSnapshot.holdsNothing(["session_id": "s", "revision": 3], but: "b"), "as the server answers: no windows field")
    }
}
