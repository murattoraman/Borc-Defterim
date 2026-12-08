//
//  DataExportManager.swift
//  BorcDefterim
//
//  Created by Murat Toraman on 13.10.2026.
//

import Foundation
import SwiftData
import UIKit

/// Borç verilerini dışa aktarma ve içe aktarma yöneticisi
class DataExportManager {
    
    // MARK: - Export (Dışa Aktarma)
    
    /// Tüm borçları ve gelirleri JSON formatında dışa aktar
    static func exportDebts(_ debts: [Debt], incomes: [Income]) -> Result<URL, Error> {
        do {
            let exportData = BackupFile(
                version: BackupFile.currentVersion,
                debts: debts.map { DebtExportData(from: $0) },
                incomes: incomes.map { IncomeExportData(from: $0) }
            )
            
            // JSON'a çevir
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            
            let jsonData = try encoder.encode(exportData)
            
            // Geçici dosyaya kaydet
            let fileName = "BorcDefterim_Yedek_\(formattedDate()).json"
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            
            try jsonData.write(to: tempURL)
            
            print("✅ Export başarılı: \(tempURL.path)")
            return .success(tempURL)
            
        } catch {
            print("❌ Export hatası: \(error)")
            return .failure(error)
        }
    }
    
    // MARK: - Import (İçe Aktarma)
    
    /// JSON dosyasından borçları içe aktar
    static func importDebts(from url: URL, context: ModelContext) -> Result<ImportResult, Error> {
        do {
            // Güvenlik kontrolü - dosyaya erişim izni al
            // Bazı konumlar (ör. uygulamanın kendi klasörü) için izin gerekmez ve false döner
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess { url.stopAccessingSecurityScopedResource() }
            }
            
            // JSON dosyasını oku
            let jsonData = try Data(contentsOf: url)
            
            // JSON'dan decode et
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            
            // Çözümlenemeyen dosyada sistemin İngilizce teknik mesajı yerine anlaşılır bir hata göster
            // Yeni format: { debts, incomes }. Eski yedekler yalnızca borç dizisidir; onlar da desteklenir.
            let importedData: [DebtExportData]
            let importedIncomes: [IncomeExportData]
            if let backup = try? decoder.decode(BackupFile.self, from: jsonData) {
                importedData = backup.debts
                importedIncomes = backup.incomes ?? []
            } else if let legacy = try? decoder.decode([DebtExportData].self, from: jsonData) {
                importedData = legacy
                importedIncomes = []
            } else {
                return .failure(ImportError.invalidFormat)
            }
            
            // Mevcut borçları kontrol et (duplicate önleme)
            let existingDebts = try context.fetch(FetchDescriptor<Debt>())
            let existingIDs = Set(existingDebts.map { $0.id })
            
            var importedCount = 0
            var skippedCount = 0
            var updatedCount = 0
            
            for data in importedData {
                if existingIDs.contains(data.id) {
                    // Zaten var - atla veya güncelle
                    if let existingDebt = existingDebts.first(where: { $0.id == data.id }) {
                        // Güncelle
                        existingDebt.name = data.name
                        existingDebt.amount = data.amount
                        existingDebt.dueDate = data.dueDate
                        existingDebt.isPaid = data.isPaid
                        existingDebt.notes = data.notes
                        data.applySchedulingInfo(to: existingDebt)
                        updatedCount += 1
                    }
                } else {
                    // Yeni borç ekle
                    let newDebt = Debt(
                        name: data.name,
                        amount: data.amount,
                        dueDate: data.dueDate,
                        notes: data.notes,
                        isPaid: data.isPaid
                    )
                    // ID'yi koru
                    newDebt.id = data.id
                    data.applySchedulingInfo(to: newDebt)
                    context.insert(newDebt)
                    importedCount += 1
                }
            }
            
            // Gelirler: aynı ID varsa güncelle, yoksa ekle
            let existingIncomes = try context.fetch(FetchDescriptor<Income>())
            for data in importedIncomes {
                if let existing = existingIncomes.first(where: { $0.id == data.id }) {
                    data.apply(to: existing)
                    updatedCount += 1
                } else {
                    let income = Income(name: data.name, amount: data.amount, date: data.date,
                                        isRecurring: data.isRecurring)
                    income.id = data.id
                    data.apply(to: income)
                    context.insert(income)
                    importedCount += 1
                }
            }
            
            // Değişiklikleri kaydet
            try context.save()
            
            let result = ImportResult(
                imported: importedCount,
                updated: updatedCount,
                skipped: skippedCount,
                total: importedData.count + importedIncomes.count
            )
            
            print("✅ Import başarılı: \(result)")
            return .success(result)
            
        } catch {
            print("❌ Import hatası: \(error)")
            return .failure(error)
        }
    }
    
    // MARK: - Helper
    
    private static func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        return formatter.string(from: Date())
    }
}

// MARK: - Export Data Model

/// Yedek dosyasının kök yapısı (sürüm 2: borçlar + gelirler)
struct BackupFile: Codable {
    static let currentVersion = 2
    let version: Int
    let debts: [DebtExportData]
    /// Opsiyonel: gelir içermeyen dosyalar da okunabilsin
    let incomes: [IncomeExportData]?
}

/// JSON export için gelir modeli
struct IncomeExportData: Codable {
    let id: UUID
    let name: String
    let amount: Double
    let date: Date
    let isRecurring: Bool
    let endDate: Date?
    let notes: String
    
    init(from income: Income) {
        self.id = income.id
        self.name = income.name
        self.amount = income.amount
        self.date = income.date
        self.isRecurring = income.isRecurring
        self.endDate = income.endDate
        self.notes = income.notes
    }
    
    func apply(to income: Income) {
        income.name = name
        income.amount = amount
        income.date = date
        income.isRecurring = isRecurring
        income.endDate = endDate
        income.notes = notes
    }
}

/// JSON export için Codable model
struct DebtExportData: Codable {
    let id: UUID
    let name: String
    let amount: Double
    let dueDate: Date
    let isPaid: Bool
    let notes: String
    // Kredi taksiti alanları (eski yedek dosyalarında bulunmaz, o yüzden opsiyonel)
    let loanID: UUID?
    let installmentNumber: Int?
    let installmentCount: Int?
    let monthlyRepeat: Data?
    let repeatSourceID: UUID?

    init(from debt: Debt) {
        self.id = debt.id
        self.name = debt.name
        self.amount = debt.amount
        self.dueDate = debt.dueDate
        self.isPaid = debt.isPaid
        self.notes = debt.notes
        self.loanID = debt.loanID
        self.installmentNumber = debt.installmentNumber
        self.installmentCount = debt.installmentCount
        self.monthlyRepeat = debt.monthlyRepeat
        self.repeatSourceID = debt.repeatSourceID
    }

    func applySchedulingInfo(to debt: Debt) {
        debt.loanID = loanID
        debt.installmentNumber = installmentNumber
        debt.installmentCount = installmentCount
        debt.monthlyRepeat = monthlyRepeat
        debt.repeatSourceID = repeatSourceID
    }
}

// MARK: - Import Result

struct ImportResult {
    let imported: Int
    let updated: Int
    let skipped: Int
    let total: Int
    
    func message(in language: AppLanguage) -> String {
        var parts: [String] = []
        
        if imported > 0 {
            parts.append(language.t("\(imported) yeni kayıt eklendi", "\(imported) new records added"))
        }
        if updated > 0 {
            parts.append(language.t("\(updated) kayıt güncellendi", "\(updated) records updated"))
        }
        if skipped > 0 {
            parts.append(language.t("\(skipped) kayıt atlandı", "\(skipped) records skipped"))
        }
        
        return parts.isEmpty ? language.t("Hiçbir değişiklik yapılmadı", "No changes were made") : parts.joined(separator: ", ")
    }
}

// MARK: - Errors

enum ImportError: LocalizedError {
    case accessDenied
    case invalidFormat
    case noData
    
    var errorDescription: String? {
        let language = AppLanguage(
            rawValue: UserDefaults.standard.string(forKey: AppLanguage.storageKey) ?? ""
        ) ?? .turkish
        switch self {
        case .accessDenied:
            return language.t("Dosyaya erişim izni reddedildi", "Access to the file was denied")
        case .invalidFormat:
            return language.t("Dosya formatı geçersiz. Lütfen Borç Defterim'den dışa aktarılmış bir dosya seçin.",
                              "Invalid file format. Please choose a file exported from Debt Book.")
        case .noData:
            return language.t("Dosyada veri bulunamadı", "No data found in the file")
        }
    }
}
