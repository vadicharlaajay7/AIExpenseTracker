//
//  ContentView.swift
//  AIExpenseTracker
//

import SwiftUI
import PhotosUI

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

// MARK: - Main screen
struct ContentView: View {
    @StateObject private var viewModel = ExpenseScannerViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    previewCard
                    pickerButton
                    resultSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: viewModel.isLoading)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: viewModel.scannedExpense)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Expense Scanner")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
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
            .onChange(of: viewModel.scannedExpense) { newValue in
                if newValue != nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            .onChange(of: viewModel.errorMessage) { newValue in
                if newValue != nil {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        }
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

    // MARK: Picker button
    private var pickerButton: some View {
        PhotosPicker(selection: $viewModel.imageSelection, matching: .images) {
            Label(viewModel.selectedImage == nil ? "Choose Receipt" : "Scan Another",
                  systemImage: "photo.on.rectangle.angled")
                .font(.headline)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(colors: [.blue, .indigo], startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(Capsule())
                .opacity(viewModel.isLoading ? 0.5 : 1)
        }
        .disabled(viewModel.isLoading)
    }

    // MARK: Result section
    @ViewBuilder
    private var resultSection: some View {
        if viewModel.isLoading {
            SkeletonCard()
        } else if let message = viewModel.errorMessage {
            errorCard(message)
        } else if let expense = viewModel.scannedExpense {
            resultCard(expense)
        }
    }

    private func resultCard(_ expense: ExpenseReceipt) -> some View {
        VStack(spacing: 0) {
            // Hero
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    categoryChip(expense.category)
                    Spacer()
                    if expense.isSubscription { subscriptionBadge }
                }
                Text(expense.merchantName)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text(expense.formattedTotal)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(
                LinearGradient(colors: [expense.category.color.opacity(0.22), expense.category.color.opacity(0.06)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )

            // Details
            VStack(spacing: 16) {
                detailRow(icon: "calendar", title: "Date",
                          value: expense.parsedDate?.formatted(date: .abbreviated, time: .omitted) ?? expense.date)
                detailRow(icon: "percent", title: "Tax", value: expense.formattedTax)
                detailRow(icon: "banknote", title: "Before tax",
                          value: (expense.totalAmount - expense.taxAmount).formatted(.currency(code: expense.currencyCode)))
                detailRow(icon: "coloncurrencysign.circle", title: "Currency", value: expense.currencyCode)
            }
            .padding(20)

            if let seconds = viewModel.scanDuration {
                Text("Extracted in \(seconds, specifier: "%.1f") s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 12)
            }

            Button {
                withAnimation {
                    viewModel.markReviewed()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            } label: {
                Label(viewModel.isReviewed ? "Reviewed" : "Mark as Reviewed",
                      systemImage: viewModel.isReviewed ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(viewModel.isReviewed ? Color.green : Color.black)
            }
            .disabled(viewModel.isReviewed)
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
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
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
