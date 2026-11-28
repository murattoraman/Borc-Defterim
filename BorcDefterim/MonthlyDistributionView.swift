//
//  MonthlyDistributionView.swift
//  BorcDefterim
//
//  Seçili ayın borçlarının halka (pasta) grafikle dağılımı.
//

import SwiftUI
import SwiftData
import Charts

struct MonthlyDistributionView: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .turkish
    @Query(sort: \Debt.dueDate) private var allDebts: [Debt]

    @Binding var selectedMonth: Date

    @State private var filter: PaymentFilter = .all
    /// Parmak grafiğe değdiğinde seçili olan dilim (aynı dilime tekrar dokununca seçimi kaldırmak için)
    @State private var selectionAtTouchStart: String??
    /// Grafikte veya listede seçili dilim
    @State private var selectedSliceID: String?
    /// Açılış animasyonu ilerlemesi (0 → 1)
    @State private var revealProgress: Double = 0

    enum PaymentFilter: CaseIterable, Identifiable {
        case all, unpaid, paid
        var id: Self { self }
    }

    /// Grafikteki bir dilim: aynı isimli borçlar birleştirilir
    struct Slice: Identifiable {
        let id: String
        let name: String
        let amount: Double
        let color: Color
        let count: Int
    }

    // MARK: - Veri

    private var monthDebts: [Debt] {
        let calendar = Calendar.current
        return allDebts.filter { calendar.isDate($0.dueDate, equalTo: selectedMonth, toGranularity: .month) }
    }

    /// Renkler filtreden bağımsız olarak ayın tüm borçlarına göre atanır;
    /// böylece filtre değişince aynı borcun rengi değişmez.
    private var colorByName: [String: Color] {
        let names = Self.groupTotals(monthDebts).map(\.name)
        var result: [String: Color] = [:]
        for (index, name) in names.enumerated() where index < ChartPalette.maxSlots {
            result[name] = ChartPalette.color(at: index)
        }
        return result
    }

    /// Aynı isimli borçları toplar; büyükten küçüğe (eşitse ada göre) sıralar
    private static func groupTotals(_ debts: [Debt]) -> [(name: String, amount: Double, count: Int)] {
        var amounts: [String: Double] = [:]
        var counts: [String: Int] = [:]
        for debt in debts {
            amounts[debt.name, default: 0] += debt.amount
            counts[debt.name, default: 0] += 1
        }
        let entries: [(name: String, amount: Double, count: Int)] = amounts.map { name, amount in
            (name: name, amount: amount, count: counts[name] ?? 0)
        }
        return entries.sorted { lhs, rhs in
            if lhs.amount == rhs.amount { return lhs.name < rhs.name }
            return lhs.amount > rhs.amount
        }
    }

    private var filteredDebts: [Debt] {
        switch filter {
        case .all: return monthDebts
        case .unpaid: return monthDebts.filter { !$0.isPaid }
        case .paid: return monthDebts.filter { $0.isPaid }
        }
    }

    private var slices: [Slice] {
        let colors = colorByName
        let grouped = Self.groupTotals(filteredDebts).filter { $0.amount > 0 }

        var result: [Slice] = []
        var otherAmount = 0.0
        var otherCount = 0
        for entry in grouped {
            if let color = colors[entry.name] {
                result.append(Slice(id: entry.name, name: entry.name, amount: entry.amount, color: color, count: entry.count))
            } else {
                otherAmount += entry.amount
                otherCount += entry.count
            }
        }
        if otherAmount > 0 {
            result.append(Slice(id: "__other__", name: language.t("Diğer", "Other"),
                                amount: otherAmount, color: ChartPalette.other, count: otherCount))
        }
        return result
    }

    private var total: Double {
        slices.reduce(0) { $0 + $1.amount }
    }

    private var selectedSlice: Slice? {
        slices.first { $0.id == selectedSliceID }
    }

    // MARK: - Görünüm

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                MonthPickerView(selectedMonth: $selectedMonth)

                ScrollView {
                    VStack(spacing: 16) {
                        Picker(language.t("Filtre", "Filter"), selection: $filter) {
                            Text(language.t("Tümü", "All")).tag(PaymentFilter.all)
                            Text(language.t("Kalan", "Unpaid")).tag(PaymentFilter.unpaid)
                            Text(language.t("Ödenen", "Paid")).tag(PaymentFilter.paid)
                        }
                        .pickerStyle(.segmented)

                        if slices.isEmpty {
                            emptyState
                        } else {
                            chartCard
                            legendCard
                        }
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle(language.t("Aylık Dağılım", "Monthly Breakdown"))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: selectedMonth) { _, _ in
                selectedSliceID = nil
                playRevealAnimation()
            }
            .onChange(of: filter) { _, _ in
                selectedSliceID = nil
                playRevealAnimation()
            }
            .onAppear { playRevealAnimation() }
        }
    }

    private var chartCard: some View {
        VStack(spacing: 20) {
            ZStack {
                // 0) Zemine düşen yumuşak gölge
                Ellipse()
                    .fill(Color.black.opacity(0.22))
                    .frame(width: 230, height: 46)
                    .blur(radius: 14)
                    .offset(y: 96)

                // 1) Diskin kalınlığı: koyulaştırılmış dilimler aşağı doğru üst üste dizilir
                ZStack {
                    ForEach(Array(stride(from: Self.depth, to: 0, by: -2.5)), id: \.self) { offset in
                        donutChart(layer: .side)
                            .tilted()
                            .offset(y: offset)
                    }
                }
                .brightness(-0.22)
                .drawingGroup()
                .allowsHitTesting(false)

                // 2) Üst yüzey: yarı saydam cam dilimler
                donutChart(layer: .tint)
                    .tilted()
                    .allowsHitTesting(false)

                // 3) Üstten vuran ışık yansıması ve alt kenar gölgesi
                Group {
                    donutChart(layer: .highlight)
                    donutChart(layer: .rim)
                }
                .tilted()
                .allowsHitTesting(false)

                // 4) Ortadaki etiket yatırılmaz; diskin üstünde düz durur
                centerLabel
                    .frame(width: 140)
                    .offset(y: -4)
                    .allowsHitTesting(false)
                
                // 5) Dokunma katmanı: parmağın altındaki dilim anında seçilir,
                //    parmak kaydırıldıkça seçim dilimler arasında akar
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if selectionAtTouchStart == nil {
                                        selectionAtTouchStart = .some(selectedSliceID)
                                    }
                                    let slice = sliceID(at: value.location, in: geometry.size)
                                    if let slice, slice != selectedSliceID {
                                        selectedSliceID = slice
                                        UISelectionFeedbackGenerator().selectionChanged()
                                    }
                                }
                                .onEnded { value in
                                    let isTap = hypot(value.translation.width, value.translation.height) < 8
                                    let slice = sliceID(at: value.location, in: geometry.size)
                                    if isTap {
                                        // Aynı dilime tekrar dokunmak ya da boşluğa dokunmak seçimi kaldırır
                                        if slice == nil || selectionAtTouchStart == .some(slice) {
                                            selectedSliceID = nil
                                        }
                                    }
                                    selectionAtTouchStart = nil
                                }
                        )
                }
            }
            .offset(y: -14) // Eğim sonrası boş kalan üst kısmı dengeler
            .frame(height: 236)
            .animation(.spring(response: 0.22, dampingFraction: 0.8), value: selectedSliceID)
            
            paymentStatusBar
        }
        .padding(20)
        .background(ambientGlow)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .cardBackground(cornerRadius: 28)
    }
    
    /// Halka grafiğin üst üste binen katmanları
    private enum DonutLayer { case side, tint, highlight, rim }
    
    /// 3D diskin kalınlığı (nokta)
    private static let depth: CGFloat = 14
    /// Diskin geriye yatırılma açısı ve grafik yüksekliği (dokunma hesabında da kullanılır)
    fileprivate static let tiltDegrees: Double = 48
    fileprivate static let chartHeight: CGFloat = 270
    
    private func donutChart(layer: DonutLayer) -> some View {
        Chart {
            ForEach(slices) { slice in
                let isSelected = selectedSliceID == slice.id
                let isDimmed = selectedSliceID != nil && !isSelected
                SectorMark(
                    angle: .value(language.t("Tutar", "Amount"), slice.amount * revealProgress),
                    innerRadius: .ratio(isSelected ? 0.62 : 0.68),
                    outerRadius: .ratio(isSelected ? 1.0 : 0.92),
                    angularInset: 2.5
                )
                .cornerRadius(10)
                .foregroundStyle(style(for: slice, layer: layer))
                .opacity(isDimmed ? (layer == .tint || layer == .side ? 0.25 : 0.1) : 1)
                .accessibilityHidden(layer != .tint)
                .accessibilityLabel(slice.name)
                .accessibilityValue("\(currency(slice.amount)), \(percent(slice.amount))")
            }
            // Açılış animasyonu: halka saat yönünde dolarken kalan kısım boş bırakılır
            if revealProgress < 1 {
                SectorMark(angle: .value("", total * (1 - revealProgress)), innerRadius: .ratio(0.68))
                    .foregroundStyle(.clear)
            }
        }
        .chartLegend(.hidden) // Açıklama aşağıdaki listede, tutar ve yüzdeyle
    }
    
    private func style(for slice: Slice, layer: DonutLayer) -> AnyShapeStyle {
        switch layer {
        case .side:
            return AnyShapeStyle(slice.color)
        case .tint:
            // Renk, köşeden köşeye hafifçe saydamlaşır: arkadaki ışıltı içinden görünür
            return AnyShapeStyle(LinearGradient(
                colors: [slice.color.opacity(0.95), slice.color.opacity(0.6)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        case .highlight:
            // Grafiğin üst yarısına düşen beyaz parlama
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.45), location: 0),
                    .init(color: .white.opacity(0.12), location: 0.45),
                    .init(color: .white.opacity(0), location: 0.6),
                ],
                startPoint: .top, endPoint: .bottom
            ))
        case .rim:
            // Alt kenarda hafif gölge: dilimlere hacim verir
            return AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.6),
                    .init(color: .black.opacity(0.12), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            ))
        }
    }
    
    /// Kartın arkasında dilim renklerinden yumuşak ışıltı; cam efekti bunu kırarak gösterir
    private var ambientGlow: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                ForEach(Array(slices.prefix(3).enumerated()), id: \.element.id) { index, slice in
                    Circle()
                        .fill(slice.color.opacity(0.35))
                        .frame(width: size.width * 0.6, height: size.width * 0.6)
                        .offset(
                            x: [-0.28, 0.3, 0.05][index] * size.width,
                            y: [-0.25, -0.05, 0.25][index] * size.height
                        )
                }
            }
            .frame(width: size.width, height: size.height)
            .blur(radius: 60)
        }
        .opacity(revealProgress)
        .allowsHitTesting(false)
    }
    
    @ViewBuilder
    private var centerLabel: some View {
        VStack(spacing: 2) {
            if let slice = selectedSlice {
                Text(slice.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(currency(slice.amount))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(percent(slice.amount))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(slice.color)
            } else {
                Text(language.t("Toplam", "Total"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text(currency(total))
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(language.t("\(filteredDebts.count) borç", "\(filteredDebts.count) debts"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentTransition(.numericText())
        .animation(.snappy, value: selectedSliceID)
    }
    
    /// Ayın ödenen / kalan durumunu gösteren ince çubuk (filtreden bağımsız)
    private var paymentStatusBar: some View {
        let paid = monthDebts.filter(\.isPaid).reduce(0) { $0 + $1.amount }
        let monthTotal = monthDebts.reduce(0) { $0 + $1.amount }
        let unpaid = monthTotal - paid
        let paidShare = monthTotal > 0 ? paid / monthTotal : 0
        
        return VStack(spacing: 10) {
            GeometryReader { geometry in
                HStack(spacing: 3) {
                    if paid > 0 {
                        Capsule()
                            .fill(Color.green.gradient)
                            .frame(width: max(6, (geometry.size.width - 3) * paidShare))
                    }
                    if unpaid > 0 {
                        Capsule()
                            .fill(Color.orange.gradient)
                    }
                }
            }
            .frame(height: 8)
            
            HStack {
                statusLabel(title: language.t("Ödenen", "Paid"), amount: paid, color: .green,
                            icon: "checkmark.circle.fill")
                Spacer()
                statusLabel(title: language.t("Kalan", "Unpaid"), amount: unpaid, color: .orange,
                            icon: "clock.fill")
            }
        }
    }
    
    private func statusLabel(title: String, amount: Double, color: Color, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.caption)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(currency(amount))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
            }
        }
    }
    
    private var legendCard: some View {
        VStack(spacing: 4) {
            ForEach(slices) { slice in
                let share = total > 0 ? slice.amount / total : 0
                let isSelected = selectedSliceID == slice.id
                Button {
                    withAnimation(.snappy) {
                        selectedSliceID = isSelected ? nil : slice.id
                    }
                } label: {
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(slice.color.gradient)
                                .frame(width: 12, height: 12)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(slice.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if slice.count > 1 {
                                    Text(language.t("\(slice.count) kayıt", "\(slice.count) records"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Text(currency(slice.amount))
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                .foregroundStyle(.primary)
                        }
                        
                        HStack(spacing: 10) {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.secondary.opacity(0.12))
                                    Capsule()
                                        .fill(slice.color.gradient)
                                        .frame(width: max(4, geometry.size.width * share * revealProgress))
                                }
                            }
                            .frame(height: 6)
                            Text(percent(slice.amount))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                        .padding(.leading, 22)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isSelected ? slice.color.opacity(0.14) : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .cardBackground(cornerRadius: 28)
    }
    
    /// Grafiği sıfırdan doldurarak gösterir (açılışta, ay veya filtre değişince)
    private func playRevealAnimation() {
        revealProgress = 0
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) {
                revealProgress = 1
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.pie")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text(language.t("Bu ay gösterilecek borç yok", "No debts to show this month"))
                .font(.headline)
            Text(language.t("Borçlar sekmesinden borç veya kredi ekleyebilirsiniz.",
                            "You can add debts or loans from the Debts tab."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: - Yardımcılar

    /// Dokunulan noktayı yatırılmış halkadaki dilime çevirir.
    /// Eğim yüzünden halka ekranda elips görünür; dikey mesafe eğim oranıyla düzeltilir.
    private func sliceID(at point: CGPoint, in size: CGSize) -> String? {
        guard total > 0 else { return nil }
        // Perspektif nedeniyle halkanın görünen merkezi biraz aşağı kayar ve elips,
        // düz eğimden biraz daha az basık görünür (değerler çizim üzerinden ölçüldü)
        let center = CGPoint(x: size.width / 2, y: size.height / 2 + 16)
        let verticalScale = 0.73
        let dx = point.x - center.x
        let dy = (point.y - center.y) / verticalScale
        let distance = hypot(dx, dy)
        let outerRadius = min(size.width, Self.chartHeight) / 2 * 0.92
        // Ortadaki boşluğa veya halkanın çok dışına dokunulduysa dilim yok
        guard distance > outerRadius * 0.5, distance < outerRadius * 1.3 else { return nil }
        
        // Dilimler saat 12'den başlayıp saat yönünde ilerler
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        let target = angle / (2 * .pi) * total
        
        var cumulative = 0.0
        for slice in slices {
            cumulative += slice.amount
            if target <= cumulative { return slice.id }
        }
        return slices.last?.id
    }
    
    private func currency(_ value: Double) -> String {
        value.formatted(.currency(code: "TRY").locale(language.locale))
    }

    private func percent(_ value: Double) -> String {
        guard total > 0 else { return "" }
        return (value / total).formatted(.percent.precision(.fractionLength(0...1)).locale(language.locale))
    }
}

#Preview {
    MonthlyDistributionView(selectedMonth: .constant(Date()))
        .modelContainer(for: [Debt.self, Income.self])
}

// MARK: - 3D eğim

private extension View {
    /// Grafiği masaya yatırılmış bir disk gibi geriye eğer
    func tilted() -> some View {
        self
            .frame(height: MonthlyDistributionView.chartHeight)
            .rotation3DEffect(.degrees(MonthlyDistributionView.tiltDegrees), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.45)
    }
}
