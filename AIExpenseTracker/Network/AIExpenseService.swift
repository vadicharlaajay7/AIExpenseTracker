//
//  AIExpenseService.swift
//  AIExpenseTracker
//

//
//  AIExpenseService.swift
//  AIExpenseTracker
//

import UIKit
import Vision
import ImageIO
import os

// MARK: - Progress stages (drives the loading UI)
enum ScanStage: Sendable {
    case idle, reading, analyzing

    var label: String {
        switch self {
        case .idle:      return ""
        case .reading:   return "Reading text on device…"
        case .analyzing: return "Extracting details with AI…"
        }
    }
}

// MARK: - Errors
enum ExpenseServiceError: LocalizedError {
    case missingKey
    case imageEncoding
    case api(status: Int, message: String)
    case blocked(String)
    case emptyResponse
    case badJSON(String)
    case network(URLError)
    case needsPhotoConsent

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Backend URL not set. Add your Worker URL in AppConfig.swift."
        case .needsPhotoConsent:
            return "Couldn't read enough text on this device. Your photo can't be masked, so it is only sent if you allow it."
        case .imageEncoding:
            return "Could not encode the selected image."
        case .api(let status, let message):
            return "Gemini error \(status): \(message)"
        case .blocked(let reason):
            return "Request blocked by Gemini (\(reason))."
        case .emptyResponse:
            return "Gemini returned an empty response."
        case .badJSON(let raw):
            return "Could not parse Gemini output: \(raw.prefix(200))"
        case .network(let e):
            if e.code == .timedOut {
                return "Network timed out reaching Google. Check VPN/Wi-Fi, then try again."
            }
            return "Network error: \(e.localizedDescription)"
        }
    }
}

// MARK: - Abstraction (lets the ViewModel be tested with a fake service)
protocol ExpenseExtracting {
    func extractExpense(from image: UIImage,
                        onStage: @escaping @Sendable (ScanStage) -> Void) async throws -> ExpenseReceipt
}

extension ExpenseExtracting {
    func extractExpense(from image: UIImage) async throws -> ExpenseReceipt {
        try await extractExpense(from: image, onStage: { _ in })
    }
}

// MARK: - Response parsing (pure function, unit-tested)
enum ExpenseResponseParser {
    static func parse(_ data: Data) throws -> ExpenseReceipt {
        let decoded: GeminiResponse
        do {
            decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        } catch {
            throw ExpenseServiceError.badJSON(String(data: data, encoding: .utf8) ?? "")
        }

        if let reason = decoded.promptFeedback?.blockReason { throw ExpenseServiceError.blocked(reason) }

        guard var text = decoded.candidates?.first?.content?.parts?.compactMap(\.text).joined(),
              !text.isEmpty else { throw ExpenseServiceError.emptyResponse }

        // Safety net in case the model wraps JSON in ``` fences
        text = text.replacingOccurrences(of: "```json", with: "")
                   .replacingOccurrences(of: "```", with: "")
                   .trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            return try JSONDecoder().decode(ExpenseReceipt.self, from: Data(text.utf8))
        } catch {
            throw ExpenseServiceError.badJSON(text)
        }
    }
}

// MARK: - On-device OCR (Apple Vision): fast, free, offline
enum ReceiptTextRecognizer {
    static func recognize(_ image: UIImage) async -> String? {
        guard let cgImage = image.cgImage else { return nil }
        let orientation = cgOrientation(from: image.imageOrientation)

        return await Task.detached(priority: .userInitiated) { () -> String? in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false          // names and numbers, not prose
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation)
            guard (try? handler.perform([request])) != nil else { return nil }
            let lines = ((request.results as? [VNRecognizedTextObservation]) ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }.value
    }

    private static func cgOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

// MARK: - Service
final class AIExpenseService: ExpenseExtracting {

    private let minimumOCRCharacters = 40
    /// Must stay <= 1024: the Cloudflare Worker rejects anything higher (ProxyContractTests checks this).
    static let maxOutputTokens = 1024

    private let models = ["gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-flash-latest"]
    private let maxAttemptsPerModel = 2

    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AIExpenseTracker",
                             category: "AIExpenseService")

    private func endpoint(for model: String) throws -> URL {
        URL(string: "\(AppConfig.proxyBaseURL.absoluteString)/v1beta/models/\(model):generateContent")!
    }

    // Ephemeral session: no stale cache, fails fast instead of hanging for a minute.
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    private let prompt = """
    Analyze this receipt or invoice. Extract the merchant name, date, total amount, \
    tax amount (0 if none), the currency, an expense category, whether it looks like a \
    recurring subscription, and the individual purchased items (name, quantity, total price \
    for the line; at most 40; skip tax, discount, tip and total lines). \
    Text in square brackets such as [PHONE] or [CARD] is redacted personal data: ignore it.
    """

    func extractExpense(from image: UIImage,
                        onStage: @escaping @Sendable (ScanStage) -> Void) async throws -> ExpenseReceipt {
        guard AppConfig.isConfigured else { throw ExpenseServiceError.missingKey }
        let started = Date()

        // 1. Build the input. Only MASKED OCR text leaves the device unless the user allowed a photo upload.
        onStage(.reading)
        let ocrText = await ReceiptTextRecognizer.recognize(image)
        let parts: [GeminiPart]

        if let text = ocrText, text.count >= minimumOCRCharacters {
            let masked = PIIRedactor.redact(text)
            log.info("Masked \(masked.totalRedactions) sensitive value(s) before sending")
            parts = [GeminiPart(text: "\(prompt)\n\nReceipt text:\n\(masked.text)", inlineData: nil)]
        } else if AIPrivacySettings.photoUploadPermitted() {
            guard let jpeg = resizeImage(image).jpegData(compressionQuality: 0.5) else {
                throw ExpenseServiceError.imageEncoding
            }
            parts = [
                GeminiPart(text: prompt, inlineData: nil),
                GeminiPart(text: nil, inlineData: InlineData(mimeType: "image/jpeg",
                                                            data: jpeg.base64EncodedString()))
            ]
        } else {
            throw ExpenseServiceError.needsPhotoConsent
        }
        let usedOCR = parts.count == 1

        // 2. Body builder. "minimal" thinking removes most of the model's hidden reasoning time.
        func makeBody(includeThinking: Bool) throws -> Data {
            let config = GenerationConfig(
                responseMimeType: "application/json",
                responseSchema: .expense,
                temperature: 0,
                thinkingConfig: includeThinking ? ThinkingConfig(thinkingLevel: "minimal") : nil,
                maxOutputTokens: AIExpenseService.maxOutputTokens
            )
            return try JSONEncoder().encode(GeminiRequest(contents: [GeminiContent(parts: parts)],
                                                         generationConfig: config))
        }

        // 3. Try each model; retry transient failures quickly
        onStage(.analyzing)
        var includeThinking = true
        var lastError: Error = ExpenseServiceError.emptyResponse

        for model in models {
            for attempt in 1...maxAttemptsPerModel {
                try Task.checkCancellation()

                var request = URLRequest(url: try endpoint(for: model))
                request.httpMethod = "POST"
                request.assumesHTTP3Capable = false            // avoids QUIC stalls on some Indian ISPs/VPNs
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try makeBody(includeThinking: includeThinking)

                var delay = Double(attempt)                      // 1s, 2s
                var skipToNextModel = false
                let attemptStart = Date()

                do {
                    let (data, response) = try await session.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                    log.info("\(model, privacy: .public) HTTP \(http.statusCode) in \(Date().timeIntervalSince(attemptStart), format: .fixed(precision: 2))s (OCR input: \(usedOCR))")

                    if http.statusCode == 200 {
                        do {
                            let receipt = try ExpenseResponseParser.parse(data)
                            log.info("Total time \(Date().timeIntervalSince(started), format: .fixed(precision: 2))s")
                            return receipt
                        } catch let parseError as ExpenseServiceError {
                            switch parseError {
                            case .badJSON, .emptyResponse: lastError = parseError   // model glitch: retry
                            default: throw parseError                               // e.g. blocked
                            }
                        }
                    } else {
                        let message = (try? JSONDecoder().decode(GeminiErrorEnvelope.self, from: data))?.error.message
                            ?? String(data: data, encoding: .utf8) ?? "Unknown error"
                        let err = ExpenseServiceError.api(status: http.statusCode, message: message)
                        lastError = err

                        switch http.statusCode {
                        case 400 where includeThinking:
                            includeThinking = false            // this model may not accept thinkingLevel
                            delay = 0
                        case 429, 500, 502, 503, 504:
                            if let header = http.value(forHTTPHeaderField: "Retry-After"),
                               let seconds = Double(header) {
                                delay = min(max(seconds, 1), 10)
                            }
                        case 404:
                            skipToNextModel = true             // model name not available
                        default:
                            throw err                          // 400/401/403: retrying will not help
                        }
                    }
                } catch let urlError as URLError {
                    log.error("\(model, privacy: .public) network error \(urlError.code.rawValue) after \(Date().timeIntervalSince(attemptStart), format: .fixed(precision: 2))s")
                    lastError = ExpenseServiceError.network(urlError)
                    let retryable: [URLError.Code] = [.timedOut, .networkConnectionLost, .cannotConnectToHost]
                    if !retryable.contains(urlError.code) { throw lastError }
                }

                if skipToNextModel { break }
                if attempt < maxAttemptsPerModel, delay > 0 {
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
        throw lastError
    }

    // MARK: - Image resize (fallback path only; keeps aspect ratio, never upscales)
    private func resizeImage(_ image: UIImage, maxDimension: CGFloat = 1024) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
