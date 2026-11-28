//
//  AppLanguage.swift
//  BorcDefterim
//
//  Uygulama içi dil seçimi (Türkçe / İngilizce).
//

import SwiftUI

/// Uygulamada seçilebilen diller
enum AppLanguage: String, CaseIterable, Identifiable {
    case turkish = "tr"
    case english = "en"

    /// @AppStorage anahtarı
    static let storageKey = "appLanguage"

    var id: String { rawValue }

    /// Tarih, ay adı ve sayı biçimleri için kullanılan locale
    var locale: Locale {
        switch self {
        case .turkish: return Locale(identifier: "tr_TR")
        case .english: return Locale(identifier: "en_US")
        }
    }

    /// Dil seçicide gösterilen ad (her dil kendi adıyla)
    var displayName: String {
        switch self {
        case .turkish: return "Türkçe"
        case .english: return "English"
        }
    }

    /// Seçili dile göre metni döndürür
    func t(_ turkish: String, _ english: String) -> String {
        self == .turkish ? turkish : english
    }
}
