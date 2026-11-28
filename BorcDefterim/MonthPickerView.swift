//
//  MonthPickerView.swift
//  BorcDefterim
//
//  Sekmeler arasında ortak kullanılan ay seçici.
//

import SwiftUI

struct MonthPickerView: View {
    @Binding var selectedMonth: Date

    var body: some View {
        HStack {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }

            Spacer()

            VStack(spacing: 4) {
                Text(selectedMonth, format: .dateTime.month(.wide))
                    .font(.title2.bold())
                    .contentTransition(.numericText())
                Text(selectedMonth, format: .dateTime.year())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
    }

    private func changeMonth(by value: Int) {
        if let newDate = Calendar.current.date(byAdding: .month, value: value, to: selectedMonth) {
            withAnimation(.snappy) {
                selectedMonth = newDate
            }
        }
    }
}

// MARK: - Glass / klasik kart arka planı

extension View {
    /// iOS 26+ cihazlarda Liquid Glass, eski sürümlerde klasik kart görünümü
    @ViewBuilder
    func cardBackground(cornerRadius: CGFloat = 20) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        }
    }
}

extension View {
    /// Daire biçiminde cam: iOS 26+ Liquid Glass, eski sürümlerde buzlu malzeme
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .circle)
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
        }
    }
}

#Preview {
    MonthPickerView(selectedMonth: .constant(Date()))
}
