import XCTest
@testable import AIExpenseTracker

/// Guards the contract with the Cloudflare Worker (worker/src/validate.js).
/// If the app starts sending a field the Worker rejects, this fails before users see HTTP 400s.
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
                                               maxOutputTokens: AIExpenseService.maxOutputTokens)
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

    func testGenerationConfigUsesOnlyAllowedKeys() throws {
        let json = try encodedRequest(withImage: false)
        let config = try XCTUnwrap(json["generationConfig"] as? [String: Any])
        let allowed: Set<String> = ["responseMimeType", "responseSchema", "temperature", "thinkingConfig", "maxOutputTokens"]
        XCTAssertTrue(Set(config.keys).isSubset(of: allowed), "Unexpected generationConfig keys: \(config.keys)")
    }

    func testMaxOutputTokensIsTheRealServiceValueAndWithinTheWorkerLimit() {
        XCTAssertGreaterThan(AIExpenseService.maxOutputTokens, 0)
        XCTAssertLessThanOrEqual(AIExpenseService.maxOutputTokens, 1024)
    }

    func testSchemaAsksForLineItemsButDoesNotRequireThem() throws {
        let json = try encodedRequest(withImage: false)
        let config = try XCTUnwrap(json["generationConfig"] as? [String: Any])
        let schema = try XCTUnwrap(config["responseSchema"] as? [String: Any])
        let properties = try XCTUnwrap(schema["properties"] as? [String: Any])
        let items = try XCTUnwrap(properties["items"] as? [String: Any])

        XCTAssertEqual(items["type"] as? String, "ARRAY")
        let element = try XCTUnwrap(items["items"] as? [String: Any])
        XCTAssertEqual(element["type"] as? String, "OBJECT")

        let required = try XCTUnwrap(schema["required"] as? [String])
        XCTAssertFalse(required.contains("items"))                 // a receipt with no items must still parse
    }
}
