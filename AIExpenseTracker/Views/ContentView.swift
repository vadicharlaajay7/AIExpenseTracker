//
//  ContentView.swift
//  AIExpenseTracker
//

import SwiftUI
import SwiftData
import PhotosUI
import VisionKit

// MARK: - Category styling
extension ExpenseCategory {
    var icon: String {
        switch self {
        case .food:          return "fork.knife"
        case .travel:        return "airplane"
        case .shopping:      return "bag.fill"
        case .utilities:     return "bolt.fill"
        case .entertainment: return "film.fill"
        case .health:        return "cross.case.fill"
        case .other:         return "square.grid.2x2.fill"
        }
    }

    var color: Color {
        switch self {
        case .food:          return .orange
        case .travel:        return .blue
        case .shopping:      return .pink
        case .utilities:     return .yellow
        case .entertainment: return .purple
        case .health:        return .red
        case .other:         return .gray
        }
    }
}

// MARK: - Scan screen
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel = ExpenseScannerViewModel()

    @State private var showEditor = false
    @State private var showCamera = false
    @State private var cameraErrorMessage: String?
    @State private var showSaveError = false
    @State private var showDuplicateAlert = false
    @State private var saveErrorMessage = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    previewCard
                    captureButtons
                    resultSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: viewModel.isLoading)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: viewModel.scannedExpense)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Scan Receipt")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if viewModel.selectedImage != nil {
                        Button {
                            withAnimation { viewModel.reset() }
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .accessibilityLabel("Start over")
                    }
                }
            }
            .onChange(of: viewModel.scannedExpense) { _, newValue in
                if newValue != nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            .onChange(of: viewModel.errorMessage) { _, newValue in
                if newValue != nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
            .sheet(isPresented: $showEditor) {
                if let draft = viewModel.draft {
                    EditExpenseView(draft: draft, title: "Review Details") { viewModel.updateDraft($0) }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentScannerView(
                    onScan: { image in
                        showCamera = false
                        viewModel.startScan(image: image)
                    },
                    onCancel: { showCamera = false },
                    onError: { error in
                        showCamera = false
                        cameraErrorMessage = error.localizedDescription
                    }
                )
                .ignoresSafeArea()
            }
            .alert("Camera problem",
                   isPresented: Binding(get: { cameraErrorMessage != nil },
                                        set: { if !$0 { cameraErrorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(cameraErrorMessage ?? "")
            }
            .alert("Possible duplicate", isPresented: $showDuplicateAlert) {
                Button("Save Anyway") { save(allowDuplicate: true) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(duplicateMessage)
            }
            .alert("Couldn't save", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveErrorMessage)
            }
        }
    }

    private func save(allowDuplicate: Bool = false) {
        do {
            switch try viewModel.save(in: modelContext, allowDuplicate: allowDuplicate) {
            case .saved:
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .duplicateFound:
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                showDuplicateAlert = true
            }
        } catch {
            saveErrorMessage = error.localizedDescription
            showSaveError = true
        }
    }

    private var duplicateMessage: String {
        guard let match = viewModel.duplicateMatches.first else { return "" }
        let existing = match.existing
        let amount = existing.total.formatted(.currency(code: existing.currency))
        let date = existing.date.formatted(date: .abbreviated, time: .omitted)
        let how = match.confidence == .exact ? "looks identical to" : "looks very similar to"
        return "This receipt \(how) one you already saved: \(existing.merchantName), \(amount), \(date)."
    }

    // MARK: Preview card
    private var previewCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))

            if let image = viewModel.selectedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(10)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.viewfinder")
                        .font(.system(size: 56, weight: .light))
                        .foregroundStyle(LinearGradient(colors: [.blue, .indigo],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text("Scan a receipt")
                        .font(.headline)
                    Text("Pick a photo of a bill and AI will pull out the merchant, date, total and tax.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            if viewModel.isLoading { loadingOverlay }
        }
        .frame(height: 300)
        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
    }

    private var loadingOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.black.opacity(0.45))
            VStack(spacing: 14) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.3)
                Text(viewModel.stage.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
            }
        }
        .transition(.opacity)
    }

    // MARK: Capture buttons
    private var cameraAvailable: Bool { VNDocumentCameraViewController.isSupported }

    private var captureButtons: some View {
        VStack(spacing: 12) {
            if cameraAvailable {
                Button { showCamera = true } label: {
                    Label("Scan with Camera", systemImage: "camera.viewfinder")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing))
                        .clipShape(Capsule())
                        .opacity(viewModel.isLoading ? 0.5 : 1)
                }
                .disabled(viewModel.isLoading)
            }

            PhotosPicker(selection: $viewModel.imageSelection, matching: .images) {
                Label(viewModel.selectedImage == nil ? "Choose from Photos" : "Choose Another Photo",
                      systemImage: "photo.on.rectangle.angled")
                    .font(.headline)
                    .foregroundColor(cameraAvailable ? .primary : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background {
                        if cameraAvailable {
                            Capsule().fill(Color(.tertiarySystemFill))
                        } else {
                            Capsule().fill(LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .opacity(viewModel.isLoading ? 0.5 : 1)
            }
            .disabled(viewModel.isLoading)
        }
    }

    // MARK: Result section
    @ViewBuilder
    private var resultSection: some View {
        if viewModel.isLoading {
            SkeletonCard()
        } else if let message = viewModel.errorMessage {
            errorCard(message)
        } else if let draft = viewModel.draft {
            resultCard(draft)
        }
    }

    private func resultCard(_ draft: ExpenseDraft) -> some View {
        let tint = draft.category.color
        let currency = draft.currencyCode

        return VStack(spacing: 0) {
            // Hero
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    categoryChip(draft.category)
                    Spacer()
                    if draft.isSubscription { subscriptionBadge }
                }
                Text(draft.merchantName)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text(draft.formattedTotal)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(
                LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.06)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )

            // Details
            VStack(spacing: 16) {
                detailRow(icon: "calendar", title: "Date",
                          value: draft.date.formatted(date: .abbreviated, time: .omitted))
                detailRow(icon: "percent", title: "Tax",
                          value: draft.tax?.formatted(.currency(code: currency)) ?? draft.taxText)
                if let total = draft.total, let tax = draft.tax {
                    detailRow(icon: "banknote", title: "Before tax",
                              value: (total - tax).formatted(.currency(code: currency)))
                }
                detailRow(icon: "coloncurrencysign.circle", title: "Currency", value: currency)
            }
            .padding(20)

            if !draft.items.isEmpty { itemsSection(draft.items, currency: currency) }

            if let error = draft.validationError {
                Label("Fix before saving: \(error.localizedDescription)",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundColor(.orange)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }

            if let seconds = viewModel.scanDuration {
                Text("Extracted in \(seconds, specifier: "%.1f") s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 12)
            }

            // Actions
            HStack(spacing: 12) {
                Button { showEditor = true } label: {
                    Label("Edit", systemImage: "pencil")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(.tertiarySystemFill))
                        .foregroundColor(.primary)
                        .clipShape(Capsule())
                }
                .disabled(viewModel.isReviewed)

                Button { save() } label: {
                    Label(viewModel.isReviewed ? "Saved" : "Save to History",
                          systemImage: viewModel.isReviewed ? "checkmark.circle.fill" : "tray.and.arrow.down.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(viewModel.isReviewed ? Color.green : Color.indigo)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                        .opacity(draft.validationError != nil && !viewModel.isReviewed ? 0.5 : 1)
                }
                .disabled(viewModel.isReviewed || draft.validationError != nil)
            }
            .padding(16)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func errorCard(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 34))
                .foregroundColor(.orange)
            Text("Couldn't read this receipt")
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if viewModel.needsPhotoConsent {
                Button {
                    viewModel.retryWithPhotoUpload()
                } label: {
                    Label("Send photo this once (not masked)", systemImage: "photo")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.orange.opacity(0.15))
                        .foregroundColor(.orange)
                        .clipShape(Capsule())
                }
            } else {
                Button {
                    viewModel.retry()
                } label: {
                    Label("Try Again", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.orange.opacity(0.15))
                        .foregroundColor(.orange)
                        .clipShape(Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func itemsSection(_ items: [LineItem], currency: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Items (\(items.count))")
                .font(.subheadline.weight(.semibold))
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.quantity == 1 ? item.name : "\(item.name) × \(item.quantity.formatted())")
                        .lineLimit(2)
                    Spacer()
                    Text(item.price.formatted(.currency(code: currency)))
                        .fontWeight(.medium)
                }
                .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    // MARK: Small components
    private func categoryChip(_ category: ExpenseCategory) -> some View {
        Label(category.rawValue, systemImage: category.icon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(category.color.opacity(0.18))
            .foregroundColor(category.color)
            .clipShape(Capsule())
    }

    private var subscriptionBadge: some View {
        Label("Recurring", systemImage: "arrow.triangle.2.circlepath")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.indigo.opacity(0.15))
            .foregroundColor(.indigo)
            .clipShape(Capsule())
    }

    private func detailRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 28)
                .foregroundColor(.secondary)
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
        .font(.subheadline)
    }
}

// MARK: - Loading skeleton
struct SkeletonCard: View {
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            bar(width: 110, height: 24)
            bar(width: 180, height: 20)
            bar(width: 220, height: 44)
            ForEach(0..<3, id: \.self) { _ in bar(width: nil, height: 16) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .opacity(pulse ? 0.5 : 1)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
        .onAppear { pulse = true }
    }

    private func bar(width: CGFloat?, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.gray.opacity(0.25))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}
