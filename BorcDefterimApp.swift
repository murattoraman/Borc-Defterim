//
//  BorcDefterimApp.swift
//  BorcDefterim
//
//  Created by Murat Toraman on 13.10.2026.
//

import SwiftUI
import SwiftData
import UserNotifications

@main
struct BorcDefterimApp: App {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    
    init() {
        // Uygulama açıkken gelen hatırlatıcılar da banner olarak görünsün
        UNUserNotificationCenter.current().delegate = ReminderNotificationDelegate.shared
    }
    
    var body: some Scene {
        WindowGroup {
            SplashScreenView()
                .environment(\.locale, language.locale)
        }
        .modelContainer(for: [Debt.self, Income.self])
    }
}
