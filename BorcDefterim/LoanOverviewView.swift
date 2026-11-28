//
//  LoanOverviewView.swift
//  BorcDefterim
//
//  Kalan kredi borcunun önümüzdeki 12 aylık görünümü: azalan bakiye grafiği,
//  aylık ödeme tablosu ve kredi bazında özet.
//

import SwiftUI
import SwiftData
import Charts

struct LoanOverviewView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @Query(sort: \Debt.dueDate) private var allDebts: [Debt]

    /// Grafikte parmakla seçilen ay
    @State private var selectedDate: Date?
    /// Seçili kredi; nil ise tüm krediler birlikte gösterilir
    @State private var selectedLoanID: UUID?

    /// Bir ayın kalan borç ve ödeme bilgisi
    struct MonthPoint: Identifiable {
        let month: Date
        /// Ay başında kalan kredi borcu (o ayın taksiti dahil)
        let remaining: Double
        /// O ay ödenecek (ödenmemiş) taksit toplamı
        let payment: Double
        var id: Date { month }
    }

    /// Kredi bazında özet
    struct LoanSummary: Identifiable {
        let id: UUID
        let name: String
        let paidCount: Int
        let totalCount: Int
        let remaining: Double
        let monthlyAmount: Double
        let lastDate: Date
    }

    // MARK: - Veri

    private var calendar: Calendar { .current }

    private var currentMonthStart: Date {
        calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
    }

    /// Seçili kredi hâlâ varsa onu döndürür (silinmişse "Tümü"ne düşer)
    private var selectedLoan: LoanSummary? {
        guard let selectedLoanID else { return nil }
        return loans.first { $0.id == selectedLoanID }
    }

    /// Seçime göre gösterilecek taksitler (tüm krediler veya tek kredi)
    private var scopedInstallments: [Debt] {
        let installments = allDebts.filter(\.isInstallment)
        guard let loan = selectedLoan else { return installments }
        return installments.filter { $0.loanID == loan.id }
    }

    private var unpaidInstallments: [Debt] {
        scopedInstallments.filter { !$0.isPaid }
    }

    private var totalRemaining: Double {
        unpaidInstallments.reduce(0) { $0 + $1.amount }
    }

    /// Vadesi geçmiş ama ödenmemiş taksitler
    private var overdueInstallments: [Debt] {
        unpaidInstallments.filter { $0.dueDate < currentMonthStart }
    }

    private var points: [MonthPoint] {
        let unpaid = unpaidInstallments
        return (0..<12).compactMap { offset in
            guard let start = calendar.date(byAdding: .month, value: offset, to: currentMonthStart),
                  let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
            // İlk ayda gecikmiş taksitler de kalan borca dahil
            let remaining = unpaid
                .filter { offset == 0 || $0.dueDate >= start }
                .reduce(0) { $0 + $1.amount }
            let payment = unpaid
                .filter { $0.dueDate >= start && $0.dueDate < end }
                .reduce(0) { $0 + $1.amount }
            return MonthPoint(month: start, remaining: remaining, payment: payment)
        }
        // Kredi bittikten sonraki (kalan borcu 0 olan) aylar gösterilmez.
        // Kalan borç aydan aya hiç artmadığı için bu, son taksit ayında kesmek demektir.
        .filter { $0.remaining > 0 }
    }

    private var loans: [LoanSummary] {
        let grouped = Dictionary(grouping: allDebts.filter(\.isInstallment)) { $0.loanID! }
        return grouped.compactMap { id, items in
            guard let first = items.first else { return nil }
            let unpaid = items.filter { !$0.isPaid }
            return LoanSummary(
                id: id,
                name: first.name,
                paidCount: items.count - unpaid.count,
                totalCount: first.installmentCount ?? items.count,
                remaining: unpaid.reduce(0) { $0 + $1.amount },
                monthlyAmount: first.amount,
                lastDate: items.map(\.dueDate).max() ?? first.dueDate
            )
        }
        .sorted { $0.remaining == $1.remaining ? $0.name < $1.name : $0.remaining > $1.remaining }
    }

    private var selectedPoint: MonthPoint? {
        guard let selectedDate else { return nil }
        return points.first { calendar.isDate($0.month, equalTo: selectedDate, toGranularity: .month) }
    }

    // MARK: - Görünüm

    var body: some View {
        NavigationStack {
            ScrollView {
                if loans.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 16) {
                        loanSelector
                        headerCard
                        if totalRemaining > 0 {
                            chartCard
                            monthlyTableCard
                        }
                        if selectedLoan == nil {
                            loansCard
                        }
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .animation(.snappy, value: selectedLoanID)
            .onChange(of: selectedLoanID) { _, _ in selectedDate = nil }
            .navigationTitle(language.t("Kredilerim", "My Loans"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Üstte yatay kaydırılabilir kredi seçici: Tümü + her kredi
    private var loanSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                selectorChip(title: language.t("Tümü", "All"), isSelected: selectedLoan == nil) {
                    selectedLoanID = nil
                }
                ForEach(loans) { loan in
                    selectorChip(
                        title: loan.name,
                        isSelected: selectedLoan?.id == loan.id,
                        isClosed: loan.remaining == 0
                    ) {
                        selectedLoanID = loan.id
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func selectorChip(title: String, isSelected: Bool, isClosed: Bool = false,
                              action: @escaping () -> Void) -> some View {
        let label = HStack(spacing: 4) {
            if isClosed {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption)
            }
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)

        Button(action: action) {
            if isSelected {
                label
                    .foregroundStyle(.white)
                    .background(ChartPalette.primary, in: Capsule())
            } else {
                label
                    .foregroundStyle(.primary)
                    .cardBackground(cornerRadius: 100)
            }
        }
        .buttonStyle(.plain)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(selectedLoan.map { language.t("\($0.name) · Kalan Borç", "\($0.name) · Remaining") }
                 ?? language.t("Toplam Kalan Kredi Borcu", "Total Remaining Loan Debt"))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let loan = selectedLoan, loan.remaining == 0 {
                Label(language.t("Kredi kapandı", "Loan closed"), systemImage: "checkmark.seal.fill")
                    .font(.title2.bold())
                    .foregroundStyle(.green)
            } else {
                Text(currency(totalRemaining))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }

            HStack(spacing: 12) {
                miniStat(
                    title: language.t("Bu Ay", "This Month"),
                    value: currency(points.first?.payment ?? 0)
                )
                if let loan = selectedLoan {
                    miniStat(
                        title: language.t("Ödenen Taksit", "Paid"),
                        value: "\(loan.paidCount)/\(loan.totalCount)"
                    )
                    miniStat(
                        title: language.t("Bitiş", "Ends"),
                        value: loan.lastDate.formatted(.dateTime.month(.abbreviated).year().locale(language.locale))
                    )
                } else {
                    miniStat(
                        title: language.t("Aktif Kredi", "Active Loans"),
                        value: "\(loans.filter { $0.remaining > 0 }.count)"
                    )
                    if let last = loans.filter({ $0.remaining > 0 }).map(\.lastDate).max() {
                        miniStat(
                            title: language.t("Bitiş", "Ends"),
                            value: last.formatted(.dateTime.month(.abbreviated).year().locale(language.locale))
                        )
                    }
                }
            }

            if let loan = selectedLoan {
                ProgressView(value: Double(loan.paidCount), total: Double(max(loan.totalCount, 1)))
                    .tint(loan.remaining > 0 ? ChartPalette.primary : .green)
                Text(language.t(
                    "Aylık taksit \(currency(loan.monthlyAmount)) · Toplam \(currency(loan.monthlyAmount * Double(loan.totalCount)))",
                    "Monthly \(currency(loan.monthlyAmount)) · Total \(currency(loan.monthlyAmount * Double(loan.totalCount)))"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if !overdueInstallments.isEmpty {
                Label(
                    language.t(
                        "\(overdueInstallments.count) gecikmiş taksit var (\(currency(overdueInstallments.reduce(0) { $0 + $1.amount })))",
                        "\(overdueInstallments.count) overdue installments (\(currency(overdueInstallments.reduce(0) { $0 + $1.amount })))"
                    ),
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .cardBackground()
    }

    private func miniStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(language.t("\(points.count) Aylık Kalan Borç",
                                points.count == 1 ? "Remaining Debt, Next Month" : "Remaining Debt, Next \(points.count) Months"))
                    .font(.headline)
                Group {
                    if let point = selectedPoint {
                        Text("\(point.month.formatted(.dateTime.month(.wide).year().locale(language.locale))): \(currency(point.remaining))")
                    } else {
                        Text(language.t("Ay başındaki kalan borç · grafiğe dokunun",
                                        "Remaining at start of month · touch the chart"))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            }

            Chart {
                ForEach(points) { point in
                    AreaMark(
                        x: .value(language.t("Ay", "Month"), point.month, unit: .month),
                        y: .value(language.t("Kalan", "Remaining"), point.remaining)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [ChartPalette.primary.opacity(0.35), ChartPalette.primary.opacity(0.02)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value(language.t("Ay", "Month"), point.month, unit: .month),
                        y: .value(language.t("Kalan", "Remaining"), point.remaining)
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(ChartPalette.primary)

                    // Az ay kaldığında (ör. tek nokta) çizgi görünmez; noktalar her ayı belirgin kılar
                    PointMark(
                        x: .value(language.t("Ay", "Month"), point.month, unit: .month),
                        y: .value(language.t("Kalan", "Remaining"), point.remaining)
                    )
                    .symbolSize(points.count <= 3 ? 60 : 24)
                    .foregroundStyle(ChartPalette.primary)
                }

                if let point = selectedPoint {
                    RuleMark(x: .value(language.t("Ay", "Month"), point.month, unit: .month))
                        .foregroundStyle(Color.secondary.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    PointMark(
                        x: .value(language.t("Ay", "Month"), point.month, unit: .month),
                        y: .value(language.t("Kalan", "Remaining"), point.remaining)
                    )
                    .symbolSize(90)
                    .foregroundStyle(ChartPalette.primary)
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartXAxis {
                // Her ay için etiket: verideki ayların kendisi kullanılır, hiçbiri atlanmaz
                AxisMarks(values: points.map(\.month)) { value in
                    AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                    AxisValueLabel(centered: false, collisionResolution: .disabled) {
                        if let date = value.as(Date.self) {
                            Text(monthLabel(date))
                                .font(.system(size: 9, weight: .medium))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(compactCurrency(amount))
                        }
                    }
                }
            }
            .frame(height: 220)
        }
        .padding(20)
        .cardBackground()
    }

    private var monthlyTableCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text(language.t("Ay", "Month"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(language.t("Ödenecek", "Payment"))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Text(language.t("Kalan Borç", "Remaining"))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ForEach(points) { point in
                Divider().padding(.leading, 16)
                HStack {
                    Text(point.month.formatted(.dateTime.month(.wide).year().locale(language.locale)))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(point.payment > 0 ? currency(point.payment) : "–")
                        .foregroundStyle(point.payment > 0 ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Text(currency(point.remaining))
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.footnote)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(selectedPoint?.id == point.id ? ChartPalette.primary.opacity(0.1) : .clear)
            }
        }
        .cardBackground()
    }

    private var loansCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(language.t("Krediler", "Loans"))
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 4)

            ForEach(Array(loans.enumerated()), id: \.element.id) { index, loan in
                if index > 0 { Divider().padding(.leading, 16) }
                Button {
                    selectedLoanID = loan.id
                } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(loan.name)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if loan.remaining > 0 {
                            Text(currency(loan.remaining))
                                .font(.subheadline.weight(.semibold))
                        } else {
                            Label(language.t("Kapandı", "Closed"), systemImage: "checkmark.seal.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                    ProgressView(value: Double(loan.paidCount), total: Double(max(loan.totalCount, 1)))
                        .tint(loan.remaining > 0 ? ChartPalette.primary : .green)
                    HStack {
                        Text(language.t("\(loan.paidCount)/\(loan.totalCount) taksit ödendi",
                                        "\(loan.paidCount)/\(loan.totalCount) installments paid"))
                        Spacer()
                        Text(language.t("Aylık \(currency(loan.monthlyAmount))",
                                        "\(currency(loan.monthlyAmount))/month"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(16)
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            
            Text(language.t("Ayrıntıları görmek için bir krediye dokunun", "Tap a loan to see its details"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        .cardBackground()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "building.columns")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text(language.t("Henüz kredi yok", "No loans yet"))
                .font(.headline)
            Text(language.t("Borçlar sekmesinde + → Kredi Ekle ile kredi ekleyebilirsiniz.",
                            "Add a loan from the Debts tab with + → Add Loan."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.vertical, 100)
    }

    // MARK: - Biçimlendirme

    private func currency(_ value: Double) -> String {
        value.formatted(.currency(code: "TRY").precision(.fractionLength(0...2)).locale(language.locale))
    }

    /// X ekseni için 3 harfli ay adı (Oca, Şub… / Jan, Feb…); 12 ay dar ekrana sığsın diye
    private func monthLabel(_ date: Date) -> String {
        let name = date.formatted(.dateTime.month(.abbreviated).locale(language.locale))
        return String(name.replacingOccurrences(of: ".", with: "").prefix(3))
    }

    /// Eksen etiketleri için kısa biçim (ör. ₺40B / ₺40K)
    private func compactCurrency(_ value: Double) -> String {
        // iOS 17 uyumluluğu için sayı kısaltılır, ₺ elle eklenir
        let number = value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(language.locale))
        return "₺\(number)"
    }
}

#Preview {
    LoanOverviewView()
        .modelContainer(for: [Debt.self, Income.self])
}
