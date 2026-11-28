//
//  ContentView.swift
//  BorcDefterim
//
//  Created by Murat Toraman on 13.10.2026.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Debt.dueDate) private var allDebts: [Debt]
    @Query(sort: \Income.date) private var allIncomes: [Income]
    
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    /// Sekmeler arasında paylaşılan seçili ay
    @Binding var selectedMonth: Date
    @State private var showingAddDebt = false
    @State private var debtToEdit: Debt?
    @State private var showingSettings = false
    @State private var showingAddLoan = false
    /// "Krediyi Kapat" onayı beklenen kredinin herhangi bir taksiti
    @State private var loanToClose: Debt?
    /// Silme seçenekleri (tek taksit / tüm kredi) sorulan taksit
    @State private var installmentToDelete: Debt?
    @State private var showingAddIncome = false
    @State private var incomeToEdit: Income?
    /// Silme seçenekleri sorulan sabit gelir
    @State private var recurringIncomeToDelete: Income?

    // Seçili aya göre filtrelenmiş borçlar
    private var filteredDebts: [Debt] {
        let calendar = Calendar.current
        let selectedMonthValue = calendar.component(.month, from: selectedMonth)
        let selectedYearValue = calendar.component(.year, from: selectedMonth)
        
        return allDebts.filter { debt in
            debt.month == selectedMonthValue && debt.year == selectedYearValue
        }
    }
    
    // İstatistikler
    private var totalAmount: Double {
        filteredDebts.reduce(0) { $0 + $1.amount }
    }
    
    private var paidAmount: Double {
        filteredDebts.filter { $0.isPaid }.reduce(0) { $0 + $1.amount }
    }
    
    private var unpaidAmount: Double {
        totalAmount - paidAmount
    }
    
    /// Seçili ayda sayılan gelirler (sabit gelirler her ay, tek seferlikler kendi ayında)
    private var monthIncomes: [Income] {
        allIncomes
            .filter { $0.applies(to: selectedMonth) }
            .sorted { $0.isRecurring == $1.isRecurring ? $0.amount > $1.amount : $0.isRecurring }
    }
    
    private var incomeTotal: Double {
        monthIncomes.reduce(0) { $0 + $1.amount }
    }
    
    /// Gelirden bu ayın tüm borçları düşüldükten sonra kalan
    private var leftAfterDebts: Double {
        incomeTotal - totalAmount
    }
    
    private var hasMonthData: Bool {
        !filteredDebts.isEmpty || !monthIncomes.isEmpty
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Ay Seçici
                MonthPickerView(selectedMonth: $selectedMonth)
                
                // İstatistikler
                if hasMonthData {
                    VStack(spacing: 12) {
                        if !monthIncomes.isEmpty {
                            incomeSummaryCard
                        }
                        statisticsSection
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                }
                
                // Gelir ve Borç Listesi
                if hasMonthData {
                    debtListView
                } else {
                    emptyStateView
                }
            }
            .navigationTitle(language.t("Borç Yönetimi", "Debt Manager"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Label(language.t("Ayarlar", "Settings"), systemImage: "gearshape")
                    }
                }
                
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showingAddDebt = true
                        } label: {
                            Label(language.t("Borç Ekle", "Add Debt"), systemImage: "doc.badge.plus")
                        }
                        Button {
                            showingAddLoan = true
                        } label: {
                            Label(language.t("Kredi Ekle", "Add Loan"), systemImage: "building.columns")
                        }
                        Divider()
                        Button {
                            showingAddIncome = true
                        } label: {
                            Label(language.t("Gelir Ekle", "Add Income"), systemImage: "arrow.down.circle")
                        }
                    } label: {
                        Label(language.t("Ekle", "Add"), systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddDebt) {
                AddDebtView(selectedMonth: selectedMonth)
            }
            .sheet(isPresented: $showingAddLoan) {
                AddLoanView(selectedMonth: selectedMonth)
            }
            .sheet(isPresented: $showingAddIncome) {
                AddIncomeView(selectedMonth: selectedMonth)
            }
            .sheet(item: $incomeToEdit) { income in
                AddIncomeView(selectedMonth: selectedMonth, income: income)
            }
            .confirmationDialog(
                language.t("Sabit Geliri Kaldır", "Remove Fixed Income"),
                isPresented: Binding(
                    get: { recurringIncomeToDelete != nil },
                    set: { if !$0 { recurringIncomeToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: recurringIncomeToDelete
            ) { income in
                Button(language.t("Bu Aydan İtibaren Durdur", "Stop From This Month"), role: .destructive) {
                    stopIncome(income, from: selectedMonth)
                }
                Button(language.t("Tüm Aylardan Sil", "Delete From All Months"), role: .destructive) {
                    deleteIncome(income)
                }
                Button(language.t("İptal", "Cancel"), role: .cancel) { }
            } message: { income in
                Text(language.t(
                    "\"\(income.name)\" her ay tekrarlanan bir gelir. Önceki aylar korunsun mu?",
                    "\"\(income.name)\" repeats every month. Keep it in previous months?"
                ))
            }
            .alert(
                language.t("Krediyi Kapat?", "Close Loan?"),
                isPresented: Binding(
                    get: { loanToClose != nil },
                    set: { if !$0 { loanToClose = nil } }
                ),
                presenting: loanToClose
            ) { debt in
                Button(language.t("İptal", "Cancel"), role: .cancel) { }
                Button(language.t("Krediyi Kapat", "Close Loan")) {
                    closeLoan(of: debt)
                }
            } message: { debt in
                let unpaid = installments(of: debt).filter { !$0.isPaid }
                let remaining = unpaid.reduce(0) { $0 + $1.amount }
                let remainingText = remaining.formatted(.currency(code: "TRY").locale(language.locale))
                Text(language.t(
                    "\"\(debt.name)\" kredisinin ödenmemiş \(unpaid.count) taksiti (toplam \(remainingText)) tek seferde ödendi olarak işaretlenecek.",
                    "\(unpaid.count) unpaid installments of \"\(debt.name)\" (total \(remainingText)) will be marked as paid at once."
                ))
            }
            .confirmationDialog(
                language.t("Taksiti Sil", "Delete Installment"),
                isPresented: Binding(
                    get: { installmentToDelete != nil },
                    set: { if !$0 { installmentToDelete = nil } }
                ),
                titleVisibility: .visible,
                presenting: installmentToDelete
            ) { debt in
                Button(language.t("Sadece Bu Taksiti Sil", "Delete Only This Installment"), role: .destructive) {
                    deleteDebt(debt)
                }
                Button(
                    language.t(
                        "Tüm Krediyi Sil (\(installments(of: debt).count) taksit)",
                        "Delete Entire Loan (\(installments(of: debt).count) installments)"
                    ),
                    role: .destructive
                ) {
                    deleteLoan(of: debt)
                }
                Button(language.t("İptal", "Cancel"), role: .cancel) { }
            } message: { debt in
                Text(language.t(
                    "\"\(debt.name)\" bir kredi taksiti. Bu işlem geri alınamaz.",
                    "\"\(debt.name)\" is a loan installment. This action cannot be undone."
                ))
            }
            .sheet(item: $debtToEdit) { debt in
                AddDebtView(debt: debt, selectedMonth: selectedMonth)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }
    
    // MARK: - Alt Görünümler
    
    /// Gelir ve gelirden borçlar düşüldükten sonra kalan tutar
    private var incomeSummaryCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Label(language.t("Gelir", "Income"), systemImage: "arrow.down.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(currency(incomeTotal))
                    .font(.headline)
                    .foregroundStyle(.teal)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            Divider().frame(height: 36)
            
            VStack(alignment: .trailing, spacing: 4) {
                Text(leftAfterDebts >= 0
                     ? language.t("Borçlardan Sonra Kalan", "Left After Debts")
                     : language.t("Gelir Açığı", "Shortfall"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(currency(abs(leftAfterDebts)))
                    .font(.headline)
                    .foregroundStyle(leftAfterDebts >= 0 ? .green : .red)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(Color.teal.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    
    private var statisticsSection: some View {
        HStack(spacing: 20) {
            StatisticCard(
                title: language.t("Toplam", "Total"),
                amount: totalAmount,
                color: .blue
            )
            
            StatisticCard(
                title: language.t("Ödendi", "Paid"),
                amount: paidAmount,
                color: .green
            )
            
            StatisticCard(
                title: language.t("Kalan", "Remaining"),
                amount: unpaidAmount,
                color: .orange
            )
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "tray")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            
            Text(language.t("Bu Ay Kayıt Yok", "Nothing This Month"))
                .font(.title2.bold())
            
            Text(language.t("Borç, kredi veya gelir eklemek için '+' butonuna tıklayın", "Tap the '+' button to add a debt, loan or income"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var debtListView: some View {
        List {
            if !monthIncomes.isEmpty {
                Section(language.t("Gelirler", "Income")) {
                    ForEach(monthIncomes, id: \.id) { income in
                        IncomeRowView(income: income)
                            .contentShape(Rectangle())
                            .onTapGesture { incomeToEdit = income }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    requestDelete(income)
                                } label: {
                                    Label(language.t("Sil", "Delete"), systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    incomeToEdit = income
                                } label: {
                                    Label(language.t("Düzenle", "Edit"), systemImage: "pencil")
                                }
                                .tint(.blue)
                            }
                    }
                }
            }
            
            if !filteredDebts.isEmpty {
            Section {
            ForEach(filteredDebts, id: \.id) { debt in
                DebtRowView(debt: debt) {
                    toggleDebtPaid(debt)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    debtToEdit = debt
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        requestDelete(debt)
                    } label: {
                        Label(language.t("Sil", "Delete"), systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        debtToEdit = debt
                    } label: {
                        Label(language.t("Düzenle", "Edit"), systemImage: "pencil")
                    }
                    .tint(.blue)

                    if canCloseLoan(of: debt) {
                        Button {
                            loanToClose = debt
                        } label: {
                            Label(language.t("Krediyi Kapat", "Close Loan"), systemImage: "checkmark.seal")
                        }
                        .tint(.green)
                    }
                }
                .contextMenu {
                    Button {
                        debtToEdit = debt
                    } label: {
                        Label(language.t("Düzenle", "Edit"), systemImage: "pencil")
                    }
                    if canCloseLoan(of: debt) {
                        Button {
                            loanToClose = debt
                        } label: {
                            Label(language.t("Krediyi Kapat", "Close Loan"), systemImage: "checkmark.seal")
                        }
                    }
                    Button(role: .destructive) {
                        requestDelete(debt)
                    } label: {
                        Label(language.t("Sil", "Delete"), systemImage: "trash")
                    }
                }
            }
            } header: {
                // Gelir yoksa eski görünüm korunur (başlıksız liste)
                if !monthIncomes.isEmpty {
                    Text(language.t("Borçlar", "Debts"))
                }
            }
            }
        }
        .listStyle(.plain)
    }
    
    // MARK: - Fonksiyonlar
    
    private func toggleDebtPaid(_ debt: Debt) {
        withAnimation {
            debt.isPaid.toggle()
        }
    }
    
    private func deleteDebt(_ debt: Debt) {
        withAnimation {
            modelContext.delete(debt)
        }
    }

    // MARK: - Gelir İşlemleri
    
    /// Sabit gelirde ne yapılacağını sor, tek seferliği direkt sil
    private func requestDelete(_ income: Income) {
        if income.isRecurring {
            recurringIncomeToDelete = income
        } else {
            deleteIncome(income)
        }
    }
    
    private func deleteIncome(_ income: Income) {
        withAnimation {
            modelContext.delete(income)
        }
        try? modelContext.save()
    }
    
    /// Sabit geliri seçili aydan itibaren sonlandırır; önceki aylarda kalmaya devam eder.
    /// Gelir zaten bu ay veya sonra başlıyorsa tamamen silinir.
    private func stopIncome(_ income: Income, from month: Date) {
        let calendar = Calendar.current
        guard let monthStart = calendar.dateInterval(of: .month, for: month)?.start,
              let incomeStart = calendar.dateInterval(of: .month, for: income.date)?.start,
              incomeStart < monthStart,
              let previousMonth = calendar.date(byAdding: .month, value: -1, to: monthStart) else {
            deleteIncome(income)
            return
        }
        withAnimation {
            income.endDate = previousMonth
        }
        try? modelContext.save()
    }
    
    private func currency(_ value: Double) -> String {
        value.formatted(.currency(code: "TRY").locale(language.locale))
    }

    // MARK: - Kredi İşlemleri

    /// Aynı krediye ait tüm taksitler (taksit numarasına göre sıralı)
    private func installments(of debt: Debt) -> [Debt] {
        guard let loanID = debt.loanID else { return [debt] }
        return allDebts
            .filter { $0.loanID == loanID }
            .sorted { ($0.installmentNumber ?? 0) < ($1.installmentNumber ?? 0) }
    }

    /// Kredinin ödenmemiş taksiti varsa "Krediyi Kapat" gösterilir
    private func canCloseLoan(of debt: Debt) -> Bool {
        debt.isInstallment && installments(of: debt).contains { !$0.isPaid }
    }

    /// Kredi taksitlerinde önce ne silineceğini sor, normal borcu direkt sil
    private func requestDelete(_ debt: Debt) {
        if debt.isInstallment {
            installmentToDelete = debt
        } else {
            deleteDebt(debt)
        }
    }

    /// Krediyi tek seferde kapatır: ödenmemiş tüm taksitleri ödendi yapar
    private func closeLoan(of debt: Debt) {
        withAnimation {
            for installment in installments(of: debt) where !installment.isPaid {
                installment.isPaid = true
            }
        }
        try? modelContext.save()
    }

    /// Krediye ait tüm taksitleri siler
    private func deleteLoan(of debt: Debt) {
        withAnimation {
            for installment in installments(of: debt) {
                modelContext.delete(installment)
            }
        }
        try? modelContext.save()
    }
}

// MARK: - Gelir Satırı

struct IncomeRowView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    let income: Income
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: income.isRecurring ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.down.circle.fill")
                .font(.title2)
                .foregroundStyle(.teal)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(income.name)
                    .font(.headline)
                Text(income.isRecurring
                     ? language.t("Her ay", "Every month")
                     : income.date.formatted(.dateTime.day().month().year()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !income.notes.isEmpty {
                    Text(income.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            
            Spacer()
            
            Text("+\(income.amount.formatted(.currency(code: "TRY")))")
                .font(.headline)
                .foregroundStyle(.teal)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - İstatistik Kartı

struct StatisticCard: View {
    let title: String
    let amount: Double
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Text(amount, format: .currency(code: "TRY"))
                .font(.headline)
                .foregroundStyle(color)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    ContentView(selectedMonth: .constant(Date()))
        .modelContainer(for: [Debt.self, Income.self])
}
