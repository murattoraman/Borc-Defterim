//
//  SettingsView.swift
//  BorcDefterim
//
//  Created by Murat Toraman on 13.10.2026.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allDebts: [Debt]
    @Query private var allIncomes: [Income]
    
    private var hasAnyData: Bool { !allDebts.isEmpty || !allIncomes.isEmpty }
    
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @State private var showingImportPicker = false
    @State private var exportFile: ExportFile?
    @State private var showingAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingDeleteConfirmation = false
    
    // Hatırlatıcılar
    @AppStorage(ReminderSettings.enabledKey) private var remindersEnabled = false
    @AppStorage(ReminderSettings.daysBeforeKey) private var reminderDaysBefore = ReminderSettings.defaultDaysBefore
    @AppStorage(ReminderSettings.alsoOnDueDayKey) private var reminderAlsoOnDueDay = true
    @AppStorage(ReminderSettings.timeKey) private var reminderMinutesOfDay = ReminderSettings.defaultMinutesOfDay
    @State private var notificationsDenied = false
    @State private var testSent = false
    
    /// Saat seçici için dakika değerini Date'e çevirir
    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(byAdding: .minute, value: reminderMinutesOfDay,
                                      to: Calendar.current.startOfDay(for: Date())) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                reminderMinutesOfDay = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
            }
        )
    }
    
    var body: some View {
        NavigationStack {
            List {
                // Dil
                Section {
                    Picker(selection: $language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    } label: {
                        Label(language.t("Dil", "Language"), systemImage: "globe")
                    }
                }

                // Hatırlatıcılar
                reminderSection
                
                // Veri Yönetimi
                Section {
                    // Dışa Aktar
                    Button {
                        exportData()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(language.t("Verileri Dışa Aktar", "Export Data"))
                                    .foregroundStyle(.primary)
                                Text(language.t("\(allDebts.count) borç, \(allIncomes.count) gelir kaydı",
                                                "\(allDebts.count) debts, \(allIncomes.count) incomes"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(.blue)
                        }
                    }
                    .disabled(!hasAnyData)
                    
                    // İçe Aktar
                    Button {
                        showingImportPicker = true
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(language.t("Verileri İçe Aktar", "Import Data"))
                                    .foregroundStyle(.primary)
                                Text(language.t("JSON dosyası seçin", "Choose a JSON file"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "square.and.arrow.down")
                                .foregroundStyle(.green)
                        }
                    }
                    
                } header: {
                    Text(language.t("Veri Yönetimi", "Data Management"))
                } footer: {
                    Text(language.t("Borç kayıtlarınızı başka bir cihaza aktarabilir veya yedek alabilirsiniz.", "Transfer your debt records to another device or keep a backup."))
                }
                
                // Tehlikeli Bölge
                Section {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label(language.t("Tüm Verileri Sil", "Delete All Data"), systemImage: "trash")
                    }
                    .disabled(!hasAnyData)
                } header: {
                    Text(language.t("Tehlikeli Bölge", "Danger Zone"))
                } footer: {
                    Text(language.t("Bu işlem geri alınamaz!", "This action cannot be undone!"))
                }
                
                // Uygulama Bilgileri
                Section(language.t("Uygulama", "App")) {
                    if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                       let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                        LabeledContent(language.t("Versiyon", "Version"), value: "\(version) (\(build))")
                    }
                    
                    LabeledContent(language.t("Kayıt Sayısı", "Record Count"), value: "\(allDebts.count + allIncomes.count)")
                }
            }
            .navigationTitle(language.t("Ayarlar", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.t("Kapat", "Close")) {
                        dismiss()
                    }
                }
            }
            .sheet(item: $exportFile) { file in
                ShareSheet(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result: result)
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button(language.t("Tamam", "OK"), role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .alert(language.t("Tüm Verileri Sil?", "Delete All Data?"), isPresented: $showingDeleteConfirmation) {
                Button(language.t("İptal", "Cancel"), role: .cancel) { }
                Button(language.t("Sil", "Delete"), role: .destructive) {
                    deleteAllData()
                }
            } message: {
                Text(language.t("Tüm borç ve gelir kayıtlarınız silinecek. Bu işlem geri alınamaz!", "All your debt and income records will be deleted. This action cannot be undone!"))
            }
        }
    }
    
    // MARK: - Hatırlatıcılar
    
    private var reminderSection: some View {
        Section {
            Toggle(isOn: $remindersEnabled) {
                Label(language.t("Ödeme Hatırlatıcıları", "Payment Reminders"), systemImage: "bell.badge")
            }
            .onChange(of: remindersEnabled) { _, enabled in
                guard enabled else { return }
                Task {
                    let granted = await ReminderManager.requestAuthorization()
                    notificationsDenied = !granted
                    if !granted { remindersEnabled = false }
                }
            }
            
            if notificationsDenied {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label(language.t("Bildirim izni kapalı · Ayarlar'da aç", "Notifications are off · Open Settings"),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            
            if remindersEnabled {
                Picker(language.t("Ne Zaman", "When"), selection: $reminderDaysBefore) {
                    ForEach(ReminderSettings.daysBeforeOptions, id: \.self) { days in
                        Text(days == 0 ? language.t("Vade gününde", "On due date")
                                       : language.t("\(days) gün önce", days == 1 ? "1 day before" : "\(days) days before"))
                            .tag(days)
                    }
                }
                
                if reminderDaysBefore > 0 {
                    Toggle(language.t("Vade gününde de hatırlat", "Also remind on due date"), isOn: $reminderAlsoOnDueDay)
                }
                
                DatePicker(language.t("Saat", "Time"), selection: reminderTime, displayedComponents: .hourAndMinute)
                
                Button {
                    Task {
                        await ReminderManager.sendTest(language: language)
                        testSent = true
                    }
                } label: {
                    Label(testSent ? language.t("Test bildirimi 5 sn içinde gelecek", "Test arrives in 5 seconds")
                                   : language.t("Test Bildirimi Gönder", "Send Test Notification"),
                          systemImage: testSent ? "checkmark.circle" : "paperplane")
                }
            }
        } header: {
            Text(language.t("Hatırlatıcılar", "Reminders"))
        } footer: {
            Text(language.t(
                "Ödenmemiş borçlar ve kredi taksitleri için bildirim gelir. Aynı gün vadesi dolan borçlar tek bildirimde toplanır. Ödendi olarak işaretlenen borç için bildirim gelmez.",
                "You'll be notified about unpaid debts and loan installments. Debts due on the same day are combined into one notification. Paid debts aren't reminded."
            ))
        }
        .task {
            notificationsDenied = await ReminderManager.authorizationStatus() == .denied
            if notificationsDenied { remindersEnabled = false }
        }
    }
    
    // MARK: - Export
    
    private func exportData() {
        let result = DataExportManager.exportDebts(allDebts, incomes: allIncomes)
        
        switch result {
        case .success(let url):
            exportFile = ExportFile(url: url)
            
        case .failure(let error):
            alertTitle = language.t("Dışa Aktarma Hatası", "Export Error")
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    
    // MARK: - Import
    
    private func handleImport(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            importData(from: url)
            
        case .failure(let error):
            alertTitle = language.t("Dosya Seçme Hatası", "File Selection Error")
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    
    private func importData(from url: URL) {
        let result = DataExportManager.importDebts(from: url, context: modelContext)
        
        switch result {
        case .success(let importResult):
            alertTitle = language.t("İçe Aktarma Başarılı", "Import Successful")
            alertMessage = importResult.message(in: language)
            showingAlert = true
            
        case .failure(let error):
            alertTitle = language.t("İçe Aktarma Hatası", "Import Error")
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    
    // MARK: - Delete All
    
    private func deleteAllData() {
        let deletedCount = allDebts.count + allIncomes.count
        for debt in allDebts {
            modelContext.delete(debt)
        }
        for income in allIncomes {
            modelContext.delete(income)
        }
        try? modelContext.save()

        alertTitle = language.t("Silme İşlemi Tamamlandı", "Deletion Complete")
        alertMessage = language.t("\(deletedCount) kayıt silindi.", "\(deletedCount) records deleted.")
        showingAlert = true
    }
}

// MARK: - Share Sheet

/// Paylaşılacak dosya; sheet(item:) ile URL'nin sayfa açılırken hazır olmasını garanti eder
struct ExportFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
        // No update needed
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Debt.self, Income.self])
}
