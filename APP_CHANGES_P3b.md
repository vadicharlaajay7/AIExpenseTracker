# P3b setup

## 1. Edits to AIExpenseService.swift (your file has local changes, so these are exact edits)

### a) Prompt: replace the whole `private let prompt = """ ... """` with
    private let prompt = """
    Analyze this receipt or invoice. Extract the merchant name, date, total amount, \
    tax amount (0 if none), the currency, an expense category, whether it looks like a \
    recurring subscription, and the individual purchased items (name, quantity, total price \
    for the line; at most 40; skip tax, discount, tip and total lines). \
    Text in square brackets such as [PHONE] or [CARD] is redacted personal data: ignore it.
    """

### b) Add next to `private let minimumOCRCharacters = 40`
    /// Must stay <= 1024: the Cloudflare Worker rejects anything higher (ProxyContractTests checks this).
    static let maxOutputTokens = 1024

### c) Replace everything from the comment `// 1. Choose the input` up to (not including) `// 2. Body builder` with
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

(You can now delete `static var preferOCR`; nothing uses it.)

### d) In makeBody, change `maxOutputTokens: 512` to
    maxOutputTokens: AIExpenseService.maxOutputTokens

### e) In ExpenseServiceError add the case and its message
    case needsPhotoConsent
    ...
    case .needsPhotoConsent:
        return "Couldn't read enough text on this device. Your photo can't be masked, so it is only sent if you allow it."

## 2. Info.plist keys (Target > Info tab > Custom iOS Target Properties, or Build Settings)
- Privacy - Camera Usage Description (NSCameraUsageDescription):
  "Scan receipts with the camera. Text is read on your device first."
  Without this key the app CRASHES the moment the camera opens.
- Privacy - Face ID Usage Description (NSFaceIDUsageDescription):
  "Unlock your saved expenses with Face ID."
  Without it Face ID is refused and iOS falls back to the passcode.

## 3. Worker (optional but recommended: stricter generationConfig allow-list)
    cd worker && npm test && npx wrangler deploy

## 4. Test target
Add the 5 new/updated test files to the test target and replace ProxyContractTests.swift.
