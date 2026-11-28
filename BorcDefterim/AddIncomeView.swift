//
//  AddIncomeView.swift
//  BorcDefterim
//
//  Gelir ekleme / düzenleme: sabit (her ay) veya tek seferlik gelir.
//

import SwiftUI
import SwiftData

struct AddIncomeView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let selectedMonth: Date
    let incomeToEdit: Income?

    @State private var name = ""
    @State private var amount = ""
    @State private var isRecurring = true
    @State private var date = Date()
    @State private var hasEndDate = false
    @State private var endDate = Date()
    @State private var notes = ""
    @FocusState private var isAmountFocused: Bool

    init(selectedMonth: Date, income: Income? = nil) {
        self.selectedMonth = selectedMonth
        self.incomeToEdit = income
    }

    private var isEditMode: Bool { incomeToEdit != nil }

    /// "1.250,50" gibi Türkçe biçimli girişi sayıya çevirir
    private var amountValue: Double? {
        let cleaned = amount
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: ".")
        return Double(cleaned)
    }

    private var isValidInput: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && (amountValue ?? 0) > 0
            && (!isRecurring || !hasEndDate || endDate >= date)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(language.t("Gelir Türü", "Income Type"), selection: $isRecurring) {
                        Text(language.t("Her Ay (Sabit)", "Monthly (Fixed)")).tag(true)
                        Text(language.t("Tek Seferlik", "One-Time")).tag(false)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section(language.t("Gelir Bilgileri", "Income Details")) {
                    TextField(
                        isRecurring
                            ? language.t("Gelir Adı (ör. Maaş, Kira Geliri)", "Name (e.g. Salary, Rent)")
                            : language.t("Gelir Adı (ör. Prim, Ek İş)", "Name (e.g. Bonus, Side Job)"),
                        text: $name
                    )

                    HStack {
                        TextField(
                            isRecurring ? language.t("Aylık Tutar", "Monthly Amount") : language.t("Tutar", "Amount"),
                            text: $amount
                        )
                        .keyboardType(.decimalPad)
                        .focused($isAmountFocused)
                        .onChange(of: isAmountFocused) { _, focused in
                            if !focused { formatAmount() }
                        }
                        Text("₺")
                            .foregroundStyle(.secondary)
                    }

                    DatePicker(
                        isRecurring ? language.t("Başlangıç", "Starts") : language.t("Tarih", "Date"),
                        selection: $date,
                        displayedComponents: .date
                    )

                    if isRecurring {
                        Toggle(language.t("Bitiş Tarihi Var", "Has End Date"), isOn: $hasEndDate.animation())
                        if hasEndDate {
                            DatePicker(
                                language.t("Son Ay", "Last Month"),
                                selection: $endDate,
                                in: date...,
                                displayedComponents: .date
                            )
                        }
                    }
                }

                Section {
                    TextEditor(text: $notes)
                        .frame(minHeight: 70)
                } header: {
                    Text(language.t("Notlar (Opsiyonel)", "Notes (Optional)"))
                } footer: {
                    Text(isRecurring
                         ? language.t("Sabit gelir, başlangıç ayından itibaren her ay otomatik olarak gelire eklenir.",
                                      "A fixed income is counted automatically every month from its start month.")
                         : language.t("Tek seferlik gelir yalnızca seçilen tarihin ayında sayılır.",
                                      "A one-time income only counts in the month of the selected date."))
                }
            }
            .navigationTitle(isEditMode ? language.t("Geliri Düzenle", "Edit Income")
                                        : language.t("Gelir Ekle", "Add Income"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("İptal", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditMode ? language.t("Güncelle", "Update") : language.t("Kaydet", "Save")) {
                        save()
                    }
                    .disabled(!isValidInput)
                }
            }
            .onAppear(perform: loadInitialValues)
        }
    }

    // MARK: - İşlemler

    private func loadInitialValues() {
        if let income = incomeToEdit {
            name = income.name
            amount = formatNumber(income.amount)
            isRecurring = income.isRecurring
            date = income.date
            hasEndDate = income.endDate != nil
            endDate = income.endDate ?? income.date
            notes = income.notes
        } else {
            date = selectedMonth
            endDate = selectedMonth
        }
    }

    private func save() {
        guard isValidInput, let value = amountValue else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let finalEndDate = (isRecurring && hasEndDate) ? endDate : nil

        if let income = incomeToEdit {
            income.name = trimmedName
            income.amount = value
            income.isRecurring = isRecurring
            income.date = date
            income.endDate = finalEndDate
            income.notes = notes
        } else {
            modelContext.insert(Income(
                name: trimmedName,
                amount: value,
                date: date,
                isRecurring: isRecurring,
                endDate: finalEndDate,
                notes: notes
            ))
        }
        try? modelContext.save()
        dismiss()
    }

    private func formatAmount() {
        if let value = amountValue, value > 0 {
            amount = formatNumber(value)
        }
    }

    private func formatNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.groupingSeparator = "."
        formatter.decimalSeparator = ","
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

#Preview {
    AddIncomeView(selectedMonth: Date())
        .modelContainer(for: [Debt.self, Income.self])
}
