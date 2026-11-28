//
//  ChartPalette.swift
//  BorcDefterim
//
//  Grafik renkleri: renk körlüğüne uygun sabit sıralı kategorik palet.
//  Açık ve koyu mod için ayrı tonlar seçilmiştir.
//

import SwiftUI
import UIKit

enum ChartPalette {
    /// (açık mod, koyu mod) - her zaman bu sırayla atanır, döngüye girmez
    private static let pairs: [(UInt32, UInt32)] = [
        (0x2a78d6, 0x3987e5), // mavi
        (0xeb6834, 0xd95926), // turuncu
        (0x1baf7a, 0x199e70), // su yeşili
        (0xeda100, 0xc98500), // sarı
        (0xe87ba4, 0xd55181), // pembe
        (0x008300, 0x0ca30c), // yeşil
        (0x6250d6, 0x9085e9), // mor
    ]

    /// Ayrı renk alabilecek en fazla dilim; fazlası "Diğer"de toplanır
    static var maxSlots: Int { pairs.count }

    /// "Diğer" dilimi için nötr gri
    static let other = dynamic(light: 0x9a9890, dark: 0x6f6e68)

    /// Kredi grafiği gibi tek seriler için ana renk
    static let primary = color(at: 0)

    static func color(at index: Int) -> Color {
        let pair = pairs[index % pairs.count]
        return dynamic(light: pair.0, dark: pair.1)
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: 1
        )
    }
}
