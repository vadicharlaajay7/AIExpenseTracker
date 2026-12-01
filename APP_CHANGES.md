# Edits to make in AIExpenseService.swift (your file has local changes, so these are exact edits, not a replacement)

1. endpoint(for:) -> use the Worker:

       private func endpoint(for model: String) -> URL {
           URL(string: "\(AppConfig.proxyBaseURL.absoluteString)/v1beta/models/\(model):generateContent")!
       }

2. Replace   guard Secrets.isConfigured else { throw ExpenseServiceError.missingKey }
   with      guard AppConfig.isConfigured else { throw ExpenseServiceError.missingKey }

3. Delete the line   request.setValue(Secrets.geminiAPIKey, forHTTPHeaderField: "x-goog-api-key")

4. In ExpenseServiceError.errorDescription, change the .missingKey text to:
       "Backend URL not set. Add your Worker URL in AppConfig.swift."

5. Delete Secrets.swift and Secrets.example.txt, then:
       git rm --cached --ignore-unmatch AIExpenseTracker/Models/Secrets.swift
       (and remove the Secrets.swift line from .gitignore if you like)

6. In AppConfig.swift set proxyBaseURL to your real workers.dev URL, then delete
   testPlaceholderURLIsReportedAsNotConfigured from ProxyContractTests.swift.
