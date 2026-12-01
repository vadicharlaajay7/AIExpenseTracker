import XCTest
@testable import AIExpenseTracker

/// Guards the contract with the Cloudflare Worker (worker/src/validate.js).
/// If someone adds a new field to the request body, this fails before the Worker starts returning 400s.
final class ProxyContractTests: XCTestCase {

    private func encodedRequest(withImage: Bool) throws -> [String: Any] {
        var parts = [GeminiPart(text: "Analyze this receipt", inlineData: nil)]
        if withImage {
            parts.append(GeminiPart(text: nil, inlineData: InlineData(mimeType: "image/jpeg", data: "QUJD")))
        }
        let request = GeminiRequest(
            contents: [GeminiContent(parts: parts)],
            generationConfig: GenerationConfig(responseMimeType: "application/json",
                                               responseSchema: .expense,
                                               temperature: 0,
                                               thinkingConfig: ThinkingConfig(thinkingLevel: "minimal"),
                                               maxOutputTokens: 512)
        )
        let data = try JSONEncoder().encode(request)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testOnlyFieldsTheWorkerAllowsAreSent() throws {
        for withImage in [false, true] {
            let json = try encodedRequest(withImage: withImage)
            XCTAssertTrue(Set(json.keys).isSubset(of: ["contents", "generationConfig"]), "Unexpected top-level keys: \(json.keys)")

            let contents = try XCTUnwrap(json["contents"] as? [[String: Any]])
            XCTAssertEqual(contents.count, 1)
            XCTAssertTrue(Set(contents[0].keys).isSubset(of: ["parts", "role"]))

            let parts = try XCTUnwrap(contents[0]["parts"] as? [[String: Any]])
            XCTAssertEqual(parts.count, withImage ? 2 : 1)
            for part in parts {
                XCTAssertTrue(Set(part.keys).isSubset(of: ["text", "inlineData"]), "Unexpected part keys: \(part.keys)")
            }
        }
    }

    func testMaxOutputTokensIsPresentAndWithinWorkerLimit() throws {
        let json = try encodedRequest(withImage: false)
        let config = try XCTUnwrap(json["generationConfig"] as? [String: Any])
        let tokens = try XCTUnwrap(config["maxOutputTokens"] as? Int)
        XCTAssertLessThanOrEqual(tokens, 1024)
    }

  
}
