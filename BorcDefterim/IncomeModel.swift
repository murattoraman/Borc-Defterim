//
//  IncomeModel.swift
//  BorcDefterim
//
//  Gelir kaydı. Sabit gelirler (maaş gibi) tek kayıt olarak tutulur ve
//  başlangıç ayından (varsa bitiş ayına kadar) her ay için sayılır.
//  Tek seferlik gelirler yalnızca kendi ayında sayılır.
//

import Foundation
import SwiftData

@Model
final class Income {
    var id: UUID
    var name: String
    var amount: Double
    /// Tek seferlikte gelirin tarihi; sabit gelirde başlangıç ayı
    var date: Date
    /// true: her ay tekrarlayan sabit gelir
    var isRecurring: Bool
    /// Sabit gelirin son ayı (nil: süresiz devam eder)
    var endDate: Date?
    var notes: String

    init(name: String, amount: Double, date: Date, isRecurring: Bool,
         endDate: Date? = nil, notes: String = "") {
        self.id = UUID()
        self.name = name
        self.amount = amount
        self.date = date
        self.isRecurring = isRecurring
        self.endDate = endDate
        self.notes = notes
    }

    /// Bu gelir verilen ayda sayılır mı?
    func applies(to month: Date, calendar: Calendar = .current) -> Bool {
        guard let target = calendar.dateInterval(of: .month, for: month)?.start,
              let start = calendar.dateInterval(of: .month, for: date)?.start else { return false }

        guard isRecurring else { return start == target }

        if target < start { return false }
        if let endDate, let end = calendar.dateInterval(of: .month, for: endDate)?.start, target > end {
            return false
        }
        return true
    }
}
