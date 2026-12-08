import CryptoKit
import Foundation
import SwiftData

struct MonthlyDebtRepeat: Codable {
    let name: String
    let amount: Double
    let firstDueDate: Date
    let notes: String
    var lastGeneratedOffset = 0

    static func generate(through date: Date, in context: ModelContext, calendar: Calendar = .current) throws {
        let debts = try context.fetch(FetchDescriptor<Debt>())
        var existingIDs = Set(debts.map(\.id))
        var insertedDebts: [Debt] = []
        var updatedRules: [(debt: Debt, original: Data)] = []

        do {
            for source in debts {
                guard let original = source.monthlyRepeat,
                      var rule = try? JSONDecoder().decode(Self.self, from: original),
                      let start = calendar.dateInterval(of: .month, for: rule.firstDueDate)?.start,
                      let end = calendar.dateInterval(of: .month, for: date)?.start,
                      let lastOffset = calendar.dateComponents([.month], from: start, to: end).month,
                      lastOffset > rule.lastGeneratedOffset else { continue }

                for offset in (rule.lastGeneratedOffset + 1)...lastOffset {
                    guard let dueDate = calendar.date(byAdding: .month, value: offset, to: rule.firstDueDate) else { break }
                    let id = occurrenceID(source: source.id, offset: offset)
                    if existingIDs.insert(id).inserted {
                        let debt = Debt(name: rule.name, amount: rule.amount, dueDate: dueDate, notes: rule.notes)
                        debt.id = id
                        debt.repeatSourceID = source.id
                        context.insert(debt)
                        insertedDebts.append(debt)
                    }
                    rule.lastGeneratedOffset = offset
                }

                updatedRules.append((source, original))
                source.monthlyRepeat = try JSONEncoder().encode(rule)
            }
            if !updatedRules.isEmpty {
                try context.save()
            }
        } catch {
            for debt in insertedDebts {
                context.delete(debt)
            }
            for (debt, original) in updatedRules {
                debt.monthlyRepeat = original
            }
            throw error
        }
    }

    private static func occurrenceID(source: UUID, offset: Int) -> UUID {
        let digest = SHA256.hash(data: Data("\(source.uuidString):\(offset)".utf8))
        return Array(digest.prefix(16)).withUnsafeBufferPointer { bytes in
            NSUUID(uuidBytes: bytes.baseAddress!) as UUID
        }
    }
}
