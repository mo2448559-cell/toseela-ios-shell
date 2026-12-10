import SwiftUI
import MapKit
import CoreLocation

func jsonAny(_ d: Data) -> Any? { try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed) }
func numOf(_ v: Any?) -> Double? {
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String { return Double(s) }
    return nil
}
struct Addr: Identifiable {
    let id: Int
    let label: String
    let address: String
    let lat: Double
    let lon: Double
}
final class Loc: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let mgr = CLLocationManager()
    @Published var coord: CLLocationCoordinate2D? = nil
    override init() { super.init(); mgr.delegate = self }
    func ask() { mgr.requestWhenInUseAuthorization(); mgr.requestLocation() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { coord = locations.last?.coordinate }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        if s == .authorizedWhenInUse || s == .authorizedAlways { manager.requestLocation() }
    }
}
struct Gate: View {
    @EnvironmentObject var session: Session
    var onDone: () -> Void
    var body: some View {
        if session.loggedIn { CheckoutView(onDone: onDone) } else { LoginView(title: "تسجيل الدخول", note: "سجّل دخولك لاختيار العنوان وإكمال الطلب.") }
    }
}
struct CheckoutView: View {
    @EnvironmentObject var cart: Cart
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) var dismiss
    var onDone: () -> Void
    @StateObject private var loc = Loc()
    @State private var addrs: [Addr] = []
    @State private var sel: Addr? = nil
    @State private var notes = ""
    @State private var fee: Double? = nil
    @State private var quoteMsg = ""
    @State private var err = ""
    @State private var busy = false
    @State private var placed: Int? = nil
    @State private var showSaveAddr = false
    @State private var saveLabel = ""
    @State private var saveAddrText = ""
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "إتمام الطلب", onBack: { dismiss() })
            if let p = placed { doneView(p) } else { form }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .task { await loadAddrs() }
        .task {
            if UserDefaults.standard.bool(forKey: "demoAddrSave") {
                sel = Addr(id: 0, label: "موقعي الحالي", address: "إحداثيات 24.71000, 46.67000", lat: 24.71, lon: 46.67)
                saveLabel = "المنزل"; saveAddrText = "حي الاختبار، شارع 10"
                showSaveAddr = true
            }
        }
        .sheet(isPresented: $showSaveAddr) {
            VStack(spacing: 14) {
                Text("حفظ العنوان").font(.tj(18, true)).foregroundColor(.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                TextField("اسم العنوان (مثل: المنزل)", text: $saveLabel).font(.tj(16)).padding(14).background(Color.white).cornerRadius(14)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
                TextField("وصف العنوان", text: $saveAddrText).font(.tj(16)).padding(14).background(Color.white).cornerRadius(14)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
                Button { Task { await saveAddr() } } label: {
                    Text("حفظ").font(.tj(17, true)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 15).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 16))
                }.disabled(saveLabel.trimmingCharacters(in: .whitespaces).isEmpty || saveAddrText.trimmingCharacters(in: .whitespaces).isEmpty)
                Spacer()
            }.padding(20)
            .background(Color.bg.ignoresSafeArea())
            .environment(\.layoutDirection, .rightToLeft)
            .presentationDetents([.medium])
        }
        .task(id: quoteKey) { await quote() }
        .onReceive(loc.$coord) { c in
            if let c = c {
                sel = Addr(id: 0, label: "موقعي الحالي", address: String(format: "إحداثيات %.5f, %.5f", c.latitude, c.longitude), lat: c.latitude, lon: c.longitude)
            }
        }
    }
    var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("عنوان التوصيل").font(.tj(18, true)).foregroundColor(.ink)
                ForEach(addrs) { a in addrRow(a) }
                if let s = sel, s.id == 0 { addrRow(s) }
                if sel?.id == 0 {
                    Button { saveAddrText = sel?.address ?? ""; showSaveAddr = true } label: {
                        Text("حفظ هذا الموقع كعنوان").font(.tj(14, true)).foregroundColor(.brand)
                            .frame(maxWidth: .infinity).padding(.vertical, 12).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.brand))
                    }
                }
                Button { loc.ask() } label: {
                    Text("استخدم موقعي الحالي").font(.tj(15, true)).foregroundColor(.brand)
                        .frame(maxWidth: .infinity).padding(.vertical, 14).background(Color.tint).clipShape(RoundedRectangle(cornerRadius: 16))
                }
                TextField("ملاحظات للمتجر (اختياري)", text: $notes).font(.tj(15)).padding(14).background(Color.white).cornerRadius(16)
                VStack(spacing: 10) {
                    row("المجموع الفرعي", money(cart.total), false)
                    if sel == nil { Text("اختر العنوان لحساب رسوم التوصيل").font(.tj(13)).foregroundColor(.muted) }
                    else if let f = fee {
                        row("التوصيل", money(f), false)
                        row("الإجمالي", money(cart.total + f), true)
                    } else if !quoteMsg.isEmpty { Text(quoteMsg).font(.tj(13)).foregroundColor(.red) }
                    else { Text("جاري حساب التوصيل…").font(.tj(13)).foregroundColor(.muted) }
                }.padding(16).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
                if !err.isEmpty { Text(err).font(.tj(13)).foregroundColor(.red) }
                Button { Task { await place() } } label: {
                    Text(busy ? "..." : "تأكيد الطلب · كاش عند الاستلام").font(.tj(17, true)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
                }.disabled(busy || sel == nil || fee == nil).accessibilityIdentifier("confirmCustomerOrder")
            }.padding(16)
        }
    }
    func row(_ t: String, _ v: String, _ bold: Bool) -> some View {
        HStack { Text(t).font(.tj(15, bold)); Spacer(); Text(v).font(.tj(15, bold)) }
    }
    func addrRow(_ a: Addr) -> some View {
        Button { sel = a } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.circle.fill").foregroundColor(.brand).font(.system(size: 22))
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.label).font(.tj(15, true)).foregroundColor(.ink)
                    Text(a.address).font(.tj(12)).foregroundColor(.muted)
                }
                Spacer()
            }
            .padding(14).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(sel?.id == a.id && sel?.address == a.address ? Color.brand : Color.clear, lineWidth: 2))
        }
    }
    func doneView(_ id: Int) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundColor(.brand).padding(.top, 50)
            Text("تم استلام طلبك").font(.tj(22, true)).foregroundColor(.ink)
            Text("رقم الطلب #\(id)").font(.tj(16)).foregroundColor(.muted).accessibilityIdentifier("confirmedOrderID")
            Text("تابع حالته من تبويب طلباتي").font(.tj(14)).foregroundColor(.muted)
            Button { onDone() } label: {
                Text("تم").font(.tj(17, true)).foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
            }.padding(.top, 10)
            Spacer()
        }.padding(20)
    }
    func loadAddrs() async {
        if UserDefaults.standard.bool(forKey: "demoCheckout") {
            addrs = [Addr(id: 9, label: "TEST", address: "test addr", lat: 24.7, lon: 46.7)]
            sel = addrs.first
            return
        }
        guard let d = try? await Api.raw("list_addresses", ["p_token": session.token]),
              let arr = jsonAny(d) as? [[String: Any]] else { return }
        var out: [Addr] = []
        for (i, a) in arr.enumerated() {
            guard let la = numOf(a["lat"]), let lo = numOf(a["lon"] ?? a["lng"]) else { continue }
            out.append(Addr(id: Int(numOf(a["id"]) ?? Double(i + 1)), label: (a["label"] as? String) ?? "عنوان", address: (a["address"] as? String) ?? "", lat: la, lon: lo))
        }
        addrs = out
        if sel == nil { sel = out.first }
    }
    func saveAddr() async {
        guard let cur = sel, cur.id == 0 else { return }
        let lbl = saveLabel.trimmingCharacters(in: .whitespaces)
        let adr = saveAddrText.trimmingCharacters(in: .whitespaces)
        if lbl.isEmpty || adr.isEmpty { return }
        let d = try? await Api.raw("save_address", ["p_token": session.token, "p_id": NSNull(), "p_label": lbl, "p_address": adr, "p_lat": cur.lat, "p_lon": cur.lon])
        if d != nil {
            saveLabel = ""; saveAddrText = ""; showSaveAddr = false
            sel = nil
            await loadAddrs()
        }
    }
    private var quoteKey: String {
        let location = sel.map { "\($0.id):\($0.lat),\($0.lon)" } ?? "-"
        return "\(cart.store):\(cart.total):\(location)"
    }
    func quote() async {
        fee = nil; quoteMsg = ""
        let requested = quoteKey
        if UserDefaults.standard.bool(forKey: "demoCheckout") { fee = 9.04; return }
        guard let s = sel, !cart.store.isEmpty else { return }
        do {
            let d = try await Api.raw("quote_delivery", ["p_token": session.token, "p_store": cart.store, "p_sub": cart.total, "p_lat": s.lat, "p_lng": s.lon, "p_road_km": NSNull()])
            guard !Task.isCancelled, requested == quoteKey else { return }
            var o = jsonAny(d) as? [String: Any]
            if o == nil, let a = jsonAny(d) as? [[String: Any]] { o = a.first }
            if let o = o {
                if (o["out_of_range"] as? Bool) == true { quoteMsg = "العنوان خارج نطاق التوصيل لهذا المتجر"; return }
                fee = numOf(o["fee"])
                if fee == nil { quoteMsg = "تعذر حساب التوصيل" }
            } else { quoteMsg = "تعذر حساب التوصيل" }
        } catch { if !Task.isCancelled, requested == quoteKey { quoteMsg = error.localizedDescription } }
    }
    func place() async {
        guard !busy, let s = sel, fee != nil, !cart.lines.isEmpty, !session.token.isEmpty else { return }
        busy = true; err = ""
        defer { busy = false }
        let items: [[String: Any]] = cart.lines.keys.sorted().compactMap { k in
            guard let l = cart.lines[k] else { return nil }
            return ["n": l.name, "e": "🛒", "q": l.qty, "p": l.price, "pid": k]
        }
        do {
            let chk = try await Api.raw("check_cart", ["p_items": cart.lines.keys.sorted().map { k -> [String: Any] in ["pid": k, "q": cart.lines[k]?.qty ?? 0] }])
            if let rows = jsonAny(chk) as? [[String: Any]] {
                let bad = rows.filter { ($0["active"] as? Bool) == false || ((numOf($0["left"]) ?? 1) <= 0) }.map { ($0["name"] as? String) ?? "منتج" }
                if !bad.isEmpty { err = "غير متوفر الآن: " + bad.joined(separator: "، ") + ". عدّل السلة"; return }
            }
            let body: [String: Any] = ["p_token": session.token, "p_store": cart.store, "p_items": items, "p_address": s.address,
                "p_code": "", "p_lat": s.lat, "p_lng": s.lon, "p_road_km": NSNull(), "p_notes": (notes.isEmpty ? (NSNull() as Any) : (notes as Any)),
                "p_change_for": NSNull(), "p_wallet_use": 0, "p_schedule_at": NSNull(), "p_subst": "call", "p_contactless": false,
                "p_for_name": NSNull(), "p_for_phone": NSNull(), "p_referral": NSNull()]
            let d = try await Api.raw("place_order4", body)
            guard let value = numOf(jsonAny(d)), let oid = Int(exactly: value), oid > 0 else {
                err = "لم يصل تأكيد الطلب. راجع طلباتي قبل تكرار المحاولة."
                return
            }
            await MainActor.run { cart.lines = [:]; cart.store = ""; placed = oid }
        } catch {
            let m = error.localizedDescription
            err = m.contains("out of range") ? "العنوان خارج نطاق التوصيل لهذا المتجر" : m
        }
    }
}
struct Pin: Identifiable { let id = 1; let c: CLLocationCoordinate2D }
struct TrackView: View {
    let id: Int
    let store: String
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) var dismiss
    @State private var status = ""
    @State private var driver = ""
    @State private var pin: Pin? = nil
    @State private var stale = false
    @State private var loaded = false
    @State private var loadFailed = false
    @State private var cancelling = false
    @State private var cancellationDialog = false
    @State private var cancellationFeedback = ""
    @State private var trackGeneration = 0
    @State private var region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 24.7136, longitude: 46.6753), span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03))
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "طلب #\(id) · \(store)", onBack: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(statusText[status] ?? (loadFailed && !loaded ? "تعذر تحديث حالة الطلب" : (loaded ? "حالة الطلب غير معروفة" : "جاري التحديث…"))).font(.tj(15, true)).foregroundColor(.brand)
                            .padding(.horizontal, 12).padding(.vertical, 5).background(Color.tint).clipShape(Capsule())
                        Text(driver.isEmpty ? "بانتظار مندوب" : "المندوب: " + driver).font(.tj(14)).foregroundColor(.muted)
                        if stale { Text("آخر موقع معروف للمندوب (انقطع التحديث)").font(.tj(12)).foregroundColor(.orange) }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
                    if ["received", "pending", "new"].contains(status) {
                        Button("إلغاء الطلب", role: .destructive) { cancellationDialog = true }
                            .font(.tj(14, true)).frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.tint, in: RoundedRectangle(cornerRadius: 14)).disabled(cancelling)
                    }
                    if !cancellationFeedback.isEmpty { Text(cancellationFeedback).font(.tj(13)).foregroundColor(.brand) }
                    if let p = pin {
                        Map(coordinateRegion: $region, annotationItems: [p]) { q in
                            MapAnnotation(coordinate: q.c) {
                                Circle().fill(Color.blue).frame(width: 18, height: 18).overlay(Circle().stroke(Color.white, lineWidth: 3))
                            }
                        }
                        .frame(height: 340).clipShape(RoundedRectangle(cornerRadius: 20))
                        Link(destination: URL(string: "https://www.google.com/maps/search/?api=1&query=\(p.c.latitude),\(p.c.longitude)")!) {
                            Text("افتح موقع المندوب في خرائط جوجل").font(.tj(14, true)).foregroundColor(.brand)
                                .frame(maxWidth: .infinity).padding(.vertical, 12).background(Color.tint).clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                }.padding(16)
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .confirmationDialog("سبب إلغاء الطلب", isPresented: $cancellationDialog, titleVisibility: .visible) {
            ForEach(["غيّرت رأيي", "تأخر الطلب", "أخطأت في الطلب", "سبب آخر"], id: \.self) { reason in
                Button(reason, role: .destructive) { Task { await cancel(reason) } }
            }
            Button("العودة", role: .cancel) {}
        }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }
    @MainActor private func cancel(_ reason: String) async {
        guard !cancelling, ["received", "pending", "new"].contains(status), !session.token.isEmpty else { return }
        cancelling = true; cancellationFeedback = ""; defer { cancelling = false }
        do {
            _ = try await Api.raw("customer_cancel_order", ["p_token": session.token, "p_order": id, "p_reason": reason])
            await load()
            if ["cancelled", "canceled"].contains(status) { cancellationFeedback = "تم إلغاء الطلب" }
            else { cancellationFeedback = "لم يصل تأكيد الإلغاء بعد. راجع حالة الطلب." }
        } catch { await load(); cancellationFeedback = "تعذر تأكيد الإلغاء. راجع حالة الطلب قبل المحاولة مجدداً." }
    }
    @MainActor func load() async {
        trackGeneration += 1
        let requestGeneration = trackGeneration
        if UserDefaults.standard.bool(forKey: "demoTrack") {
            status = "picked"; driver = "سائق التجربة"; loaded = true
            let c = CLLocationCoordinate2D(latitude: 24.7136, longitude: 46.6753)
            pin = Pin(c: c)
            region = MKCoordinateRegion(center: c, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02))
            return
        }
        guard let d = try? await Api.raw("track_order2", ["p_token": session.token, "p_order": id]) else {
            if !Task.isCancelled, requestGeneration == trackGeneration { loadFailed = true; if pin != nil { stale = true } }
            return
        }
        var o = jsonAny(d) as? [String: Any]
        if o == nil, let a = jsonAny(d) as? [[String: Any]] { o = a.first }
        guard let t = o, !Task.isCancelled, requestGeneration == trackGeneration else { return }
        loadFailed = false
        status = (t["status"] as? String) ?? ""
        driver = (t["driver_name"] as? String) ?? ""
        loaded = true
        if let la = numOf(t["driver_lat"]), let lo = numOf(t["driver_lng"]),
           CLLocationCoordinate2DIsValid(.init(latitude: la, longitude: lo)) {
            let c = CLLocationCoordinate2D(latitude: la, longitude: lo)
            if pin == nil { region = MKCoordinateRegion(center: c, span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)) }
            pin = Pin(c: c)
            stale = (numOf(t["driver_age_s"]) ?? 0) > 60
        } else { pin = nil; stale = false }
    }
}
