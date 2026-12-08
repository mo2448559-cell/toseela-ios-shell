import Foundation
import SwiftUI
enum Api {
    static let base = "https://tjdupuiwohxjkiqlisuv.supabase.co/rest/v1/rpc/"
    static let key = "sb_publishable_IVtFmB_g5BZN5dR2oLPPJw_3q0-Hjs8"
    static func rpc<T: Decodable>(_ name: String, _ body: [String: Any] = [:], as: T.Type) async throws -> T {
        var r = URLRequest(url: URL(string: base + name)!)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (d, _) = try await URLSession.shared.data(for: r)
        return try JSONDecoder().decode(T.self, from: d)
    }
}
struct Store: Decodable, Identifiable {
    let id: String
    let store_name: String
    let category: String?
    let image: String?
    let open: Bool?
    let rating: Double?
    let eta_min: Int?
    let delivery_fee: Double?
    let min_order: Double?
    let verified: Bool?
}
func dataImage(_ s: String?) -> UIImage? {
    guard let s = s, s.hasPrefix("data:"), let c = s.firstIndex(of: ",") else { return nil }
    guard let d = Data(base64Encoded: String(s[s.index(after: c)...])) else { return nil }
    return UIImage(data: d)
}
struct Product: Decodable, Identifiable {
    let id: Int
    let n: String
    let p: Double
    let old: Double?
    let img: String?
}
final class Cart: ObservableObject {
    @Published var store = ""
    @Published var lines: [Int: (name: String, price: Double, qty: Int)] = [:]
    var count: Int { lines.values.reduce(0) { $0 + $1.qty } }
    var total: Double { lines.values.reduce(0) { $0 + $1.price * Double($1.qty) } }
    func add(_ p: Product, store s: String) {
        if store != s { lines = [:]; store = s }
        let l = lines[p.id] ?? (p.n, p.p, 0)
        lines[p.id] = (l.name, l.price, l.qty + 1)
    }
    func change(_ id: Int, _ d: Int) {
        guard var l = lines[id] else { return }
        l.qty += d
        if l.qty <= 0 { lines[id] = nil } else { lines[id] = l }
        if lines.isEmpty { store = "" }
    }
}
func money(_ v: Double) -> String { (v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v)) + " ر.س" }
