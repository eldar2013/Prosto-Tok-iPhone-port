import XCTest
@testable import ProstoTokCore

final class ProstoTokCoreTests: XCTestCase {
    func testCoreModuleIsAvailable() {
        XCTAssertNotNil(ProstoTokCoreModule.self)
    }
}
