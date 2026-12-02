//
//  GeminiRequest.swift
//  AIExpenseTracker
//
import Foundation

// MARK: - Request Models
struct GeminiRequest: Encodable {
    let contents: [GeminiContent]
    let generationConfig: GenerationConfig
}

struct GeminiContent: Encodable {
    let parts: [GeminiPart]
}

struct GeminiPart: Encodable {
    var text: String?
    var inlineData: InlineData?
}

struct InlineData: Encodable {
    let mimeType: String
    let data: String // Base64 image string
}

struct ThinkingConfig: Encodable {
    let thinkingLevel: String   // "minimal" | "low" | "medium" | "high" (Gemini 3 family)
}

struct GenerationConfig: Encodable {
    let responseMimeType: String
    let responseSchema: GeminiSchema?
    let temperature: Double?
    var thinkingConfig: ThinkingConfig? = nil
    var maxOutputTokens: Int? = nil
}

/// Minimal OpenAPI-style schema so Gemini is forced to return exact keys/types.
final class GeminiSchema: Encodable {
    let type: String
    let description: String?
    let properties: [String: GeminiSchema]?
    let required: [String]?
    let enumValues: [String]?
    let items: GeminiSchema?

    enum CodingKeys: String, CodingKey {
        case type, description, properties, required, items
        case enumValues = "enum"
    }

    init(type: String,
         description: String? = nil,
         properties: [String: GeminiSchema]? = nil,
         required: [String]? = nil,
         enumValues: [String]? = nil,
         items: GeminiSchema? = nil) {
        self.type = type
        self.description = description
        self.properties = properties
        self.required = required
        self.enumValues = enumValues
        self.items = items
    }

    static let expense = GeminiSchema(
        type: "OBJECT",
        properties: [
            "merchantName":   GeminiSchema(type: "STRING"),
            "date":           GeminiSchema(type: "STRING", description: "YYYY-MM-DD if possible"),
            "totalAmount":    GeminiSchema(type: "NUMBER"),
            "taxAmount":      GeminiSchema(type: "NUMBER", description: "0 if no tax shown"),
            "currency":       GeminiSchema(type: "STRING",
                                           description: "ISO 4217 code such as INR or USD. Infer from the symbol (₹ = INR, $ = USD)."),
            "category":       GeminiSchema(type: "STRING",
                                           enumValues: ExpenseCategory.allCases.map(\.rawValue)),
            "isSubscription": GeminiSchema(type: "BOOLEAN"),
            "items": GeminiSchema(
                type: "ARRAY",
                description: "Individual purchased items, at most 40. Skip tax, discount, tip and total lines.",
                items: GeminiSchema(
                    type: "OBJECT",
                    properties: [
                        "name":     GeminiSchema(type: "STRING"),
                        "quantity": GeminiSchema(type: "NUMBER", description: "1 if not shown"),
                        "price":    GeminiSchema(type: "NUMBER", description: "Total price for this line")
                    ],
                    required: ["name", "quantity", "price"]
                )
            )
        ],
        required: ["merchantName", "date", "totalAmount", "taxAmount", "currency", "category", "isSubscription"]
    )
}

// MARK: - Response Models
struct GeminiResponse: Decodable {
    let candidates: [Candidate]?
    let promptFeedback: PromptFeedback?
}

struct PromptFeedback: Decodable {
    let blockReason: String?
}

struct Candidate: Decodable {
    let content: ResponseContent?
    let finishReason: String?
}

struct ResponseContent: Decodable {
    let parts: [ResponsePart]?
}

struct ResponsePart: Decodable {
    let text: String?
}

struct GeminiErrorEnvelope: Decodable {
    struct Body: Decodable { let code: Int?; let message: String?; let status: String? }
    let error: Body
}
