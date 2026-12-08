//
//  MainTabView.swift
//  BorcDefterim
//
//  Alt sekme menüsü. iOS 26+ cihazlarda sistem tab bar'ı otomatik olarak
//  Liquid Glass görünür; iOS 17–18'de klasik tab bar kullanılır.
//

import SwiftUI
import SwiftData

struct MainTabView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish

    /// Borçlar ve Dağılım sekmelerinin ortak seçili ayı
    @State private var selectedMonth = Date()
    @State private var recurrenceFailed = false
    
    // Hatırlatıcılar: borçlar veya ayarlar değişince bildirimler yeniden planlanır
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var debts: [Debt]
    @AppStorage(ReminderSettings.enabledKey) private var remindersEnabled = false
    @AppStorage(ReminderSettings.daysBeforeKey) private var reminderDaysBefore = ReminderSettings.defaultDaysBefore
    @AppStorage(ReminderSettings.alsoOnDueDayKey) private var reminderAlsoOnDueDay = true
    @AppStorage(ReminderSettings.timeKey) private var reminderMinutesOfDay = ReminderSettings.defaultMinutesOfDay
    
    /// Hatırlatıcıları etkileyen her şeyin özeti; değişince yeniden planlama tetiklenir
    private var reminderSignature: String {
        let debtPart = debts
            .filter { !$0.isPaid }
            .map { "\($0.id)|\($0.name)|\($0.amount)|\($0.dueDate.timeIntervalSince1970)" }
            .sorted()
            .joined(separator: ";")
        return "\(remindersEnabled)-\(reminderDaysBefore)-\(reminderAlsoOnDueDay)-\(reminderMinutesOfDay)-\(language.rawValue)-\(debtPart)"
    }
    
    private struct RepeatRequest: Equatable {
        let month: Date
        let rules: [Data]
    }

    private func generateRepeats() {
        let calendar = Calendar.current
        let upcoming = calendar.date(byAdding: .day, value: 6, to: Date()) ?? Date()
        do {
            try MonthlyDebtRepeat.generate(through: max(selectedMonth, upcoming), in: modelContext, calendar: calendar)
        } catch {
            recurrenceFailed = true
        }
    }

    private func rescheduleReminders() async {
        let snapshot = debts
            .filter { !$0.isPaid }
            .map { ReminderDebt(name: $0.name, amount: $0.amount, dueDate: $0.dueDate) }
        await ReminderManager.reschedule(
            debts: snapshot,
            enabled: remindersEnabled,
            daysBefore: reminderDaysBefore,
            alsoOnDueDay: reminderAlsoOnDueDay,
            minutesOfDay: reminderMinutesOfDay,
            language: language
        )
    }

    var body: some View {
        TabView {
            ContentView(selectedMonth: $selectedMonth)
                .tabItem {
                    Label(language.t("Borçlar", "Debts"), systemImage: "list.bullet.rectangle")
                }

            MonthlyDistributionView(selectedMonth: $selectedMonth)
                .tabItem {
                    Label(language.t("Dağılım", "Breakdown"), systemImage: "chart.pie.fill")
                }

            LoanOverviewView()
                .tabItem {
                    Label(language.t("Krediler", "Loans"), systemImage: "chart.line.downtrend.xyaxis")
                }
        }
        .modifier(TabBarMinimizeIfAvailable())
        .task(id: RepeatRequest(month: selectedMonth, rules: debts.compactMap(\.monthlyRepeat))) {
            generateRepeats()
        }
        .alert(language.t("Tekrarlayan borçlar eklenemedi", "Could not add recurring debts"),
               isPresented: $recurrenceFailed) {
            Button(language.t("Tekrar dene", "Retry")) { generateRepeats() }
            Button(language.t("Kapat", "Close"), role: .cancel) { }
        }
        .task(id: reminderSignature) {
            // Hızlı art arda değişikliklerde (ör. kredi eklerken) tek seferde planlansın
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await rescheduleReminders()
        }
        .onChange(of: scenePhase) { _, phase in
            // Uygulamaya dönüldüğünde en yakın 60 hatırlatıcı penceresini ileri kaydır
            if phase == .active {
                generateRepeats()
                Task { await rescheduleReminders() }
            }
        }
    }
}

/// iOS 26+: aşağı kaydırınca glass tab bar küçülür; eski sürümlerde etkisiz
private struct TabBarMinimizeIfAvailable: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Debt.self, Income.self])
}
