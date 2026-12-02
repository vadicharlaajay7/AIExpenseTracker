import XCTest
import UIKit
@testable import AIExpenseTracker

final class ImageStitcherTests: XCTestCase {

    private func image(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testEmptyInputGivesNil() {
        XCTAssertNil(ImageStitcher.stackVertically([]))
    }

    func testSingleImageIsReturnedAsIs() {
        let single = image(100, 50)
        XCTAssertTrue(ImageStitcher.stackVertically([single]) === single)
    }

    func testPagesOfEqualWidthAreStacked() throws {
        let stitched = try XCTUnwrap(ImageStitcher.stackVertically([image(100, 50), image(100, 70)]))
        XCTAssertEqual(stitched.size, CGSize(width: 100, height: 120))
    }

    func testNarrowerPagesAreScaledToTheWidestWidth() throws {
        // 100x50 is scaled to 200x100, then stacked on 200x100.
        let stitched = try XCTUnwrap(ImageStitcher.stackVertically([image(100, 50), image(200, 100)]))
        XCTAssertEqual(stitched.size, CGSize(width: 200, height: 200))
    }
}
