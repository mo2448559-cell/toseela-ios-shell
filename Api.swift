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
    let stock: Int?
    let cat: String?
}
struct TopProduct: Decodable, Identifiable {
    let id: Int
    let n: String
    let p: Double
    let img: String?
    let s: String?
}
struct Promo: Decodable, Identifiable {
    let id: Int
    let title: String?
    let image: String?
    let store: String?
}
struct Offer: Identifiable { let id: Int; let store: String; let p: Product }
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
extension Api {
    static func raw(_ name: String, _ body: [String: Any]) async throws -> Data {
        var r = URLRequest(url: URL(string: base + name)!)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (d, resp) = try await URLSession.shared.data(for: r)
        if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
            let m = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["message"] as? String
            throw NSError(domain: "api", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: m ?? "تعذر الاتصال"])
        }
        return d
    }
}
final class Session: ObservableObject {
    @Published var token: String = UserDefaults.standard.string(forKey: "tok") ?? ""
    @Published var name: String = UserDefaults.standard.string(forKey: "nm") ?? ""
    var loggedIn: Bool { !token.isEmpty }
    func login(phone: String, password: String) async throws {
        let d = try await Api.raw("login", ["p_role": "customer", "p_phone": phone, "p_password": password])
        var s = ""
        var displayName = ""
        if let o = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) {
            let entry = (o as? [[String: Any]])?.first ?? (o as? [String: Any])
            if let t = entry?["token"] as? String {
                s = t
                displayName = ((entry?["profile"] as? [String: Any])?["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let t = o as? String { s = t }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "\"\n "))
        if s.isEmpty || s == "null" || s == "false" { throw NSError(domain: "api", code: 1, userInfo: [NSLocalizedDescriptionKey: "رقم الجوال أو كلمة المرور غير صحيحة"]) }
        let greetingName = displayName.isEmpty ? phone : displayName
        await MainActor.run { token = s; name = greetingName }
        UserDefaults.standard.set(s, forKey: "tok"); UserDefaults.standard.set(greetingName, forKey: "nm")
    }
    func signup(name n: String, phone p: String, password w: String, address a: String, email e: String) async throws {
        let d = try await Api.raw("signup_customer", ["p_name": n, "p_phone": p, "p_password": w, "p_address": a, "p_email": e.isEmpty ? NSNull() : e])
        var s = ""
        if let o = try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) {
            if let arr = o as? [Any], let t = arr.first as? String { s = t }
            else if let t = o as? String { s = t }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "\"\n "))
        if s.isEmpty || s == "null" || s == "true" { throw NSError(domain: "api", code: 2, userInfo: [NSLocalizedDescriptionKey: "تعذر إنشاء الحساب، حاول مرة أخرى"]) }
        await MainActor.run { token = s; name = n }
        UserDefaults.standard.set(s, forKey: "tok"); UserDefaults.standard.set(n, forKey: "nm")
    }
    func logout() { token = ""; name = ""; UserDefaults.standard.removeObject(forKey: "tok"); UserDefaults.standard.removeObject(forKey: "nm") }
}
struct OrderItem: Decodable { let n: String?; let q: Int? }
struct Order: Decodable, Identifiable {
    let id: Int
    let store_name: String?
    let status: String?
    let total: Double?
    let items: [OrderItem]?
}
let statusText: [String: String] = ["pending": "قيد المراجعة", "received": "تم الاستلام", "accepted": "المتجر يجهّز طلبك", "preparing": "المتجر يجهّز طلبك", "ready": "جاهز، بانتظار المندوب", "picked": "المندوب في الطريق إليك", "on_way": "المندوب في الطريق إليك", "on_the_way": "المندوب في الطريق إليك", "delivering": "المندوب في الطريق إليك", "delivered": "تم التوصيل", "cancelled": "ملغي", "canceled": "ملغي", "rejected": "مرفوض"]
