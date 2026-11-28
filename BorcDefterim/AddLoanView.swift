//
//  AddLoanView.swift
//  BorcDefterim
//
//  Kredi ekleme: tek seferde girilen krediden her ay için bir taksit kaydı oluşturur.
//

import SwiftUI
import SwiftData

struct AddLoanView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var loanName = ""
    @State private var monthlyAmount = ""
    @State private var firstPaymentDate = Date()
    @State private var installmentCount = 12
    @State private var notes = ""
    @FocusState private var isAmountFocused: Bool

    let selectedMonth: Date

    /// Girilebilecek en fazla vade (30 yıl)
    private let maxInstallments = 360

    // MARK: - Hesaplamalar

    /// "1.250,50" gibi Türkçe biçimli girişi sayıya çevirir
    private var monthlyAmountValue: Double? {
        let cleaned = monthlyAmount
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned)
    }

    /// i. taksitin (0'dan başlayarak) ödeme tarihi.
    /// Her seferinde ilk tarihten hesaplanır; böylece 31'i gibi günlerde kayma olmaz.
    private func paymentDate(forIndex index: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: index, to: firstPaymentDate) ?? firstPaymentDate
    }

    private var lastPaymentDate: Date {
        paymentDate(forIndex: installmentCount - 1)
    }

    private var totalAmount: Double {
        (monthlyAmountValue ?? 0) * Double(installmentCount)
    }

    private var isValidInput: Bool {
        !loanName.trimmingCharacters(in: .whitespaces).isEmpty
            && (monthlyAmountValue ?? 0) > 0
            && (1...maxInstallments).contains(installmentCount)
    }

    // MARK: - Görünüm

    var body: some View {
        NavigationStack {
            Form {
                Section(language.t("Kredi Bilgileri", "Loan Details")) {
                    TextField(language.t("Kredi Adı (ör. İhtiyaç Kredisi)", "Loan Name (e.g. Car Loan)"), text: $loanName)

                    HStack {
                        TextField(language.t("Aylık Taksit Tutarı", "Monthly Payment"), text: $monthlyAmount)
                            .keyboardType(.decimalPad)
                            .focused($isAmountFocused)
                            .onChange(of: isAmountFocused) { _, focused in
                                if !focused { formatAmount() }
                            }
                        Text("₺")
                            .foregroundStyle(.secondary)
                    }

                    DatePicker(
                        language.t("İlk Ödeme Tarihi", "First Payment Date"),
                        selection: $firstPaymentDate,
                        displayedComponents: .date
                    )

                    Stepper(value: $installmentCount, in: 1...maxInstallments) {
                        HStack {
                            Text(language.t("Vade Sayısı", "Number of Installments"))
                            Spacer()
                            TextField("", value: $installmentCount, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 50)
                        }
                    }
                }

                Section(language.t("Notlar (Opsiyonel)", "Notes (Optional)")) {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                }

                if isValidInput {
                    Section {
                        LabeledContent(language.t("İlk Taksit", "First Installment")) {
                            Text(firstPaymentDate, format: .dateTime.day().month(.wide).year())
                        }
                        LabeledContent(language.t("Son Taksit", "Last Installment")) {
                            Text(lastPaymentDate, format: .dateTime.day().month(.wide).year())
                        }
                        LabeledContent(language.t("Toplam Geri Ödeme", "Total Repayment")) {
                            Text(totalAmount, format: .currency(code: "TRY"))
                                .bold()
                        }
                    } header: {
                        Text(language.t("Özet", "Summary"))
                    } footer: {
                        Text(language.t(
                            "\(installmentCount) taksit, ilk ödeme tarihinden başlayarak her aya otomatik eklenecek.",
                            "\(installmentCount) installments will be added to each month, starting from the first payment date."
                        ))
                    }
                }
            }
            .navigationTitle(language.t("Kredi Ekle", "Add Loan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("İptal", "Cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.t("Kaydet", "Save")) {
                        saveLoan()
                    }
                    .disabled(!isValidInput)
                }
            }
            .onAppear {
                firstPaymentDate = selectedMonth
            }
        }
    }

    // MARK: - İşlemler

    private func formatAmount() {
        guard let value = monthlyAmountValue, value > 0 else { return }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.groupingSeparator = "."
        formatter.decimalSeparator = ","
        monthlyAmount = formatter.string(from: NSNumber(value: value)) ?? monthlyAmount
    }

    /// Her vade için ayrı bir taksit kaydı oluşturur (1/N, 2/N, ... N/N)
    private func saveLoan() {
        guard isValidInput, let amount = monthlyAmountValue else { return }

        let loanID = UUID()
        let name = loanName.trimmingCharacters(in: .whitespaces)

        for index in 0..<installmentCount {
            let installment = Debt(
                name: name,
                amount: amount,
                dueDate: paymentDate(forIndex: index),
                notes: notes
            )
            installment.loanID = loanID
            installment.installmentNumber = index + 1
            installment.installmentCount = installmentCount
            modelContext.insert(installment)
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    AddLoanView(selectedMonth: Date())
        .modelContainer(for: [Debt.self, Income.self])
}
