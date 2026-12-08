import SwiftData
import SwiftUI

struct PaymentScheduleView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Debt.dueDate) private var debts: [Debt]
    @Binding var selectedMonth: Date
    @State private var selectedDay: Date?
    @State private var mode: Mode = .calendar
    @State private var debtToEdit: Debt?

    private enum Mode {
        case calendar, upcoming
    }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = language.locale
        return calendar
    }

    var body: some View {
        NavigationStack {
            List {
                Picker(language.t("Görünüm", "View"), selection: $mode) {
                    Text(language.t("Takvim", "Calendar")).tag(Mode.calendar)
                    Text(language.t("Yaklaşan", "Upcoming")).tag(Mode.upcoming)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                switch mode {
                case .calendar: monthlyCalendar
                case .upcoming: upcomingPayments
                }
            }
            .navigationTitle(language.t("Ödemeler", "Payments"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.t("Bitti", "Done")) { dismiss() }
                }
            }
            .sheet(item: $debtToEdit) { debt in
                AddDebtView(debt: debt, selectedMonth: debt.dueDate)
            }
            .onChange(of: selectedMonth) { _, _ in selectedDay = nil }
        }
    }

    private var monthlyCalendar: some View {
        let dayDebts = Dictionary(grouping: debts.filter {
            calendar.isDate($0.dueDate, equalTo: selectedMonth, toGranularity: .month)
        }) { calendar.startOfDay(for: $0.dueDate) }
        let days = monthDays
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7)

        return Group {
            Section {
                VStack(spacing: 8) {
                    MonthPickerView(selectedMonth: $selectedMonth)
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(0..<7, id: \.self) { offset in
                            Text(calendar.shortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + offset) % 7])
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        ForEach(days.indices, id: \.self) { index in
                            if let day = days[index] {
                                dayButton(day, debts: dayDebts[day, default: []])
                            } else {
                                Color.clear.frame(height: 44).accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
            if let selectedDay {
                Section {
                    paymentRows(dayDebts[selectedDay, default: []], showDate: false)
                } header: {
                    Text(selectedDay, format: .dateTime.day().month(.wide))
                }
            } else {
                Text(language.t("Borçları görmek için bir güne dokun.", "Tap a day to see its debts."))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var monthDays: [Date?] {
        guard let first = calendar.dateInterval(of: .month, for: selectedMonth)?.start,
              let range = calendar.range(of: .day, in: .month, for: first) else { return [] }
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading) + range.map {
            calendar.date(byAdding: .day, value: $0 - 1, to: first).map { calendar.startOfDay(for: $0) }
        }
    }

    private func dayButton(_ day: Date, debts: [Debt]) -> some View {
        let unpaid = debts.filter { !$0.isPaid }
        let total = unpaid.reduce(0) { $0 + $1.amount }
        let color: Color = selectedDay == day ? Color.accentColor.opacity(0.18) : .clear

        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 3) {
                Text(day, format: .dateTime.day())
                    .font(.subheadline.weight(selectedDay == day ? .bold : .regular))
                if !unpaid.isEmpty {
                    Text(total, format: .number.notation(.compactName))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(color, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day, format: .dateTime.day().month(.wide).year()))
        .accessibilityValue(unpaid.isEmpty ? Text(language.t("Ödenmemiş borç yok", "No unpaid debts")) : Text(total, format: .currency(code: "TRY")))
        .accessibilityAddTraits(selectedDay == day ? .isSelected : [])
    }

    private var upcomingPayments: some View {
        let today = calendar.startOfDay(for: Date())
        let end = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let upcoming = debts.filter { !$0.isPaid && $0.dueDate >= today && $0.dueDate < end }

        return Section(language.t("Önümüzdeki 7 gün", "Next 7 days")) {
            if !upcoming.isEmpty {
                LabeledContent(language.t("Toplam", "Total")) {
                    Text(upcoming.reduce(0) { $0 + $1.amount }, format: .currency(code: "TRY"))
                        .fontWeight(.semibold)
                }
            }
            paymentRows(upcoming, showDate: true)
        }
    }

    @ViewBuilder
    private func paymentRows(_ debts: [Debt], showDate: Bool) -> some View {
        if debts.isEmpty {
            Text(language.t("Ödeme kaydı yok.", "No payments scheduled."))
                .foregroundStyle(.secondary)
        }
        ForEach(debts, id: \.id) { debt in
            Button {
                debtToEdit = debt
            } label: {
                LabeledContent {
                    Text(debt.amount, format: .currency(code: "TRY"))
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(debt.name)
                        if showDate {
                            Text(debt.dueDate, format: .dateTime.day().month(.abbreviated))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if debt.isPaid {
                            Text(language.t("Ödendi", "Paid"))
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
