import SwiftUI
extension Color {
    init(hex: UInt32) { self.init(red: Double((hex>>16)&255)/255, green: Double((hex>>8)&255)/255, blue: Double(hex&255)/255) }
    static let brand = Color(hex: 0x9F1239)
    static let brandL = Color(hex: 0xB3204A)
    static let brandD = Color(hex: 0x6E0C28)
    static let champagne = Color(hex: 0xE7C77E)
    static let tint = Color(hex: 0xFCE7EC)
    static let bg = Color(hex: 0xF7F3F4)
    static let muted = Color(hex: 0x7A6C71)
    static let line = Color(hex: 0xEADDE1)
}
