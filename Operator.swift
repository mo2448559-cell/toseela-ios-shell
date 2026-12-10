#if TOSEELA_MERCHANT || TOSEELA_DRIVER
import SwiftUI
import MapKit
import Security

private enum OperatorRole: String {
    case merchant, driver
    #if TOSEELA_DRIVER
    static let current: Self = .driver
    #else
    static let current: Self = .merchant
    #endif
    var title: String { self == .merchant ? "توصيله للتجّار" : "توصيله للسائقين" }
    var ordersRPC: String { self == .merchant ? "merchant_orders3" : "driver_orders_scoped_v1" }
}

private enum OperatorKeychain {
    static let attributes: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: Bundle.main.bundleIdentifier ?? "com.toseela.operator",
        kSecAttrAccount as String: "operator-session"]
    static func save(_ value: Data) throws {
        let result = SecItemUpdate(attributes as CFDictionary, [kSecValueData as String: value] as CFDictionary)
        let status = result == errSecItemNotFound ? SecItemAdd(attributes.merging([
            kSecValueData as String: value, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]) { _, new in new } as CFDictionary, nil) : result
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
    static func read() -> Data? {
        var item: CFTypeRef?
        let query = attributes.merging([kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]) { _, new in new }
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }
    static func clear() { SecItemDelete(attributes as CFDictionary) }
}

private struct OperatorProfile: Codable {
    let id: String
    let name: String
    let phone: String?
    let status: String?
    let vehicle: String?
    let plate_or_id: String?
}
private struct OperatorLogin: Codable {
    let token: String
    let profile: OperatorProfile
}
private struct OperatorOrder: Decodable, Identifiable {
    struct Line: Decodable { let n: String; let q: Int; let p: Double? }
    let id: Int
    let store_name: String
    let items: [Line]?
    let total: Double
    let address: String?
    let status: String
    let driver_id: String?
    let driver_name: String?
    let driver_phone: String?
    let note: String?
    let store_address: String?
    let store_lat: Double?
    let store_lng: Double?
    let dest_lat: Double?
    let dest_lng: Double?
    let arrived_store_at: String?
    let picked_up_at: String?
    let payout: Double?
    var closed: Bool { ["cancelled", "canceled", "rejected", "delivered"].contains(status) }
    var isNew: Bool { ["received", "pending", "new"].contains(status) }
    var statusLabel: String {
        switch status {
        case "received", "pending", "new": return "جديد"
        case "preparing": return "قيد التحضير"
        case "ready": return "جاهز للاستلام"
        case "on_way", "on_the_way": return "مع السائق"
        case "delivered": return "تم التوصيل"
        case "rejected": return "مرفوض"
        case "cancelled", "canceled": return "ملغي"
        default: return "حالة الطلب غير معروفة"
        }
    }
}
private struct OperatorProduct: Decodable, Identifiable {
    let id: Int
    let name: String
    let price: Double
    let stock: Int?
    let active: Bool?
    let image: String?
    let old_price: Double?
    let pcat: String?
}
private struct OperatorMetric: Decodable { let n: Int; let sales: Double?; let pay: Double? }
private struct OperatorReport: Decodable { let store: String?; let today: OperatorMetric?; let week: OperatorMetric? }
private struct OperatorAnnouncement: Decodable, Identifiable {
    let id: Int
    let body: String
    let at: String
    var expiration: Date? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = parser.date(from: at) { return date.addingTimeInterval(172_800) }
        parser.formatOptions = [.withInternetDateTime]
        return parser.date(from: at)?.addingTimeInterval(172_800)
    }
}
private struct MerchantSettings: Decodable {
    let open_from: String?
    let open_to: String?
    let closed: Bool
    let busy: Bool
    let min_order: Double?
    let zone_km: Double?
}
private struct OperatorOffer: Decodable { let order_id: Int }
private struct DriverStatement: Decodable {
    struct Entry: Decodable, Identifiable { let id: Int; let store: String?; let payout: Double? }
    let balance: Double
    let earned: Double
    let pending: Double
    let withdrawn: Double
    let orders: [Entry]
}

@MainActor private final class OperatorModel: ObservableObject {
    let role = OperatorRole.current
    @Published var session: OperatorLogin?
    @Published var orders: [OperatorOrder] = []
    @Published var products: [OperatorProduct] = []
    @Published var report: OperatorReport?
    @Published var statement: DriverStatement?
    @Published var merchantSettings: MerchantSettings?
    @Published var announcement: OperatorAnnouncement?
    @Published var offerID: Int?
    @Published var online = false
    @Published var resting = false
    @Published var working = false
    @Published var ordersAvailable = false
    @Published var error: String?
    @Published var loading = false
    var active: OperatorOrder? {
        guard role == .driver, let session else { return nil }
        return orders.first { $0.driver_id == session.profile.id && !$0.closed }
    }

    var isPreview: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--operator-fixture")
        #else
        return false
        #endif
    }
    init() {
        if isPreview {
            let name = role == .merchant ? "أسواق الندى" : "سائق تجريبي"
            session = OperatorLogin(token: "", profile: OperatorProfile(id: "fixture", name: name, phone: nil, status: nil, vehicle: nil, plate_or_id: nil))
            report = OperatorReport(store: role == .merchant ? name : nil, today: OperatorMetric(n: 1, sales: 27, pay: 10), week: nil)
            let fixture = """
            [{"id":501,"store_name":"أسواق الندى","items":[{"n":"حليب طازج","q":2,"p":9}],"total":27,
            "address":"عنوان تجريبي","status":"\(role == .merchant ? "received" : "on_way")",
            "driver_id":\(role == .merchant ? "null" : "\"fixture\""),"store_lat":24.7,"store_lng":46.7,
            "arrived_store_at":"2026-12-10T12:00:00Z","payout":10}]
            """
            orders = (try? JSONDecoder().decode([OperatorOrder].self, from: Data(fixture.utf8))) ?? []
            announcement = OperatorAnnouncement(id: -1, body: "تحديث تجريبي لخدمة التوصيل", at: ISO8601DateFormatter().string(from: Date()))
            return
        }
        if let data = OperatorKeychain.read() { session = try? JSONDecoder().decode(OperatorLogin.self, from: data) }
    }
    func signIn(_ phone: String, _ password: String) async {
        guard !working else { return }
        working = true; defer { working = false }
        do {
            let data = try await Api.raw("login", ["p_role": role.rawValue, "p_phone": phone, "p_password": password])
            let decoder = JSONDecoder()
            guard let match = (try? decoder.decode([OperatorLogin].self, from: data))?.first ?? (try? decoder.decode(OperatorLogin.self, from: data)), !match.token.isEmpty else {
                error = "رقم الجوال أو كلمة المرور غير صحيحة"; return
            }
            try OperatorKeychain.save(try JSONEncoder().encode(match))
            session = match
        } catch { self.error = "تعذر تسجيل الدخول. تأكد من بياناتك وحاول مجدداً." }
    }
    func signOut() async {
        if isPreview { session = nil; return }
        if role == .driver && online {
            await setOnline(false)
            if online { return }
        }
        OperatorKeychain.clear(); session = nil; orders = []; products = []; report = nil; announcement = nil; offerID = nil
        ordersAvailable = false; resting = false; statement = nil; merchantSettings = nil
    }
    func read<T: Decodable>(_ name: String, token: String, as type: T.Type) async throws -> T {
        let data = try await Api.raw(name, ["p_token": token])
        return try JSONDecoder().decode(type, from: data)
    }
    func refresh() async {
        guard !isPreview, let session, !loading else { return }
        loading = true; defer { loading = false }
        let token = session.token
        do {
            let found = try await read(role.ordersRPC, token: token, as: [OperatorOrder].self)
            guard self.session?.token == token, !Task.isCancelled else { return }
            orders = role == .merchant ? found : found.filter {
                $0.driver_id == session.profile.id || ($0.status == "ready" && $0.driver_id == nil)
            }
            ordersAvailable = true
        } catch {
            if !Task.isCancelled, self.session?.token == token {
                ordersAvailable = false
                if role == .driver { orders = []; offerID = nil }
                self.error = "تعذر تحديث الطلبات. اسحب للتحديث وحاول مجدداً."
            }
        }
        if let next = try? await read("get_announcements", token: token, as: [OperatorAnnouncement].self), self.session?.token == token { announcement = next.first }
        if role == .merchant,
           let list = try? await read("list_my_products2", token: token, as: [OperatorProduct].self), self.session?.token == token { products = list }
        if let metrics = try? await read(role == .merchant ? "merchant_report3" : "driver_stats", token: token, as: OperatorReport.self), self.session?.token == token { report = metrics }
        if role == .driver && ordersAvailable && online && !resting && active == nil {
            let offer = try? await read("driver_offer", token: token, as: OperatorOffer?.self)
            if self.session?.token == token { offerID = offer?.order_id }
        } else { offerID = nil }
    }
    func refreshMerchantSettings() async {
        guard role == .merchant, !isPreview, let token = session?.token else { return }
        do {
            let value = try await read("merchant_store_settings", token: token, as: MerchantSettings.self)
            if session?.token == token, !Task.isCancelled { merchantSettings = value }
        } catch {
            if !Task.isCancelled, session?.token == token { self.error = "تعذر تحميل إعدادات المتجر." }
        }
    }
    func refreshStatement() async {
        guard role == .driver, !isPreview, let token = session?.token else { return }
        if let value = try? await read("driver_statement", token: token, as: DriverStatement.self), session?.token == token, !Task.isCancelled { statement = value }
    }
    func saveProduct(id: Int?, name: String, price: Double, stock: Int, active: Bool, oldPrice: Double?, category: String, image: String?) async -> Bool {
        await change("merchant_save_product2", [
            "p_id": id.map { $0 as Any } ?? NSNull(), "p_name": name, "p_price": price,
            "p_image": image.map { $0 as Any } ?? NSNull(), "p_stock": stock, "p_active": active,
            "p_old_price": oldPrice.map { $0 as Any } ?? NSNull(), "p_clear_offer": oldPrice == nil,
            "p_pcat": category.isEmpty ? NSNull() as Any : category as Any
        ])
    }
    @discardableResult func change(_ rpc: String, _ args: [String: Any], reload: Bool = true) async -> Bool {
        guard !isPreview, !working, let token = session?.token else { return false }
        working = true; defer { working = false }
        do {
            _ = try await Api.raw(rpc, args.merging(["p_token": token]) { _, new in new })
            if reload { await refresh() }
            return true
        } catch {
            if reload { await refresh() }
            if error.localizedDescription.lowercased().contains("pin required") { self.error = "رمز التسليم مطلوب لهذا الطلب." }
            else { self.error = "تعذر تأكيد التغيير. راجع الحالة قبل إعادة المحاولة." }
            return false
        }
    }
    func setOnline(_ next: Bool) async {
        guard !next || ordersAvailable else { return }
        if await change("set_driver_online", ["p_online": next], reload: false) {
            online = next; await refresh()
        }
    }
    func setResting(_ next: Bool) async {
        if await change("set_driver_rest", ["p_rest": next], reload: false) { resting = next; await refresh() }
    }
    func acceptMerchant(_ order: OperatorOrder) async {
        // Matches the existing merchant web flow. No auto-accept setting or rejection from ready.
        guard !isPreview, !working, let token = session?.token else { return }
        working = true; defer { working = false }
        var failure = false
        do {
            _ = try await Api.raw("set_order_status2", ["p_token": token, "p_order": order.id, "p_status": "preparing"])
            _ = try await Api.raw("set_order_status2", ["p_token": token, "p_order": order.id, "p_status": "ready"])
        } catch { failure = true }
        await refresh()
        if failure { error = "تعذر تأكيد تحديث الطلب. راجع حالته قبل المحاولة مجدداً." }
    }
}

@main @MainActor struct OperatorApp: App {
    @StateObject private var model = OperatorModel()
    var body: some Scene {
        WindowGroup {
            OperatorRoot().environmentObject(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}
private struct OperatorRoot: View {
    @EnvironmentObject var m: OperatorModel
    @AppStorage("dismissedOperatorAnnouncementID") private var dismissedID = 0
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0
    @State private var phone = ""
    @State private var password = ""
    @State private var editProduct: ProductDraft?
    @State private var deleteProduct: OperatorProduct?
    @State private var settingsSheet = false
    private var dashboardTabs: [(String, String)] {
        m.role == .merchant ? [("الرئيسية", "house.fill"), ("الطلبات", "bag.fill"), ("المنتجات", "shippingbox.fill"), ("حسابي", "person.fill")] : [("الرئيسية", "house.fill"), ("الطلبات", "list.bullet.rectangle"), ("الأرباح", "banknote.fill"), ("حسابي", "person.fill")]
    }
    var body: some View {
        Group {
            if m.session == nil { loginPage } else { dashboard }
        }
        .background(Color.bg.ignoresSafeArea())
        .task(id: m.session?.token) { await m.refresh() }
        .onChange(of: phase) { next in if next == .active { Task { await m.refresh() } } }
        .sheet(item: $editProduct) { MerchantProductEditor(draft: $0).environmentObject(m) }
        .sheet(isPresented: $settingsSheet) {
            if let settings = m.merchantSettings { MerchantSettingsEditor(settings: settings).environmentObject(m) }
        }
        .confirmationDialog("حذف المنتج نهائياً؟", isPresented: Binding(get: { deleteProduct != nil }, set: { if !$0 { deleteProduct = nil } }), presenting: deleteProduct) { product in
            Button("حذف المنتج", role: .destructive) { Task { await m.change("merchant_delete_product", ["p_id": product.id]) } }
            Button("إلغاء", role: .cancel) {}
        } message: { product in Text(product.name) }
        .alert("توصيله", isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } })) {
            Button("حسناً", role: .cancel) { m.error = nil }
        } message: { Text(m.error ?? "") }
    }
    var loginPage: some View {
        ScrollView {
            VStack(spacing: 18) {
                PageHeader(title: m.role.title)
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: m.role == .merchant ? "storefront.fill" : "bicycle").font(.system(size: 29)).foregroundColor(.brand)
                    Text("تسجيل الدخول").font(.tj(25, true)).foregroundColor(.ink)
                    Text("أدخل بيانات حسابك للمتابعة").font(.tj(15)).foregroundColor(.muted)
                    TextField("رقم الجوال", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber).operatorField().accessibilityIdentifier("operatorPhone")
                    SecureField("كلمة المرور", text: $password).textContentType(.password).operatorField().accessibilityIdentifier("operatorPassword")
                    OperatorButton(title: "دخول", icon: "arrow.left.circle.fill") {
                        Task { await m.signIn(phone.trimmingCharacters(in: .whitespacesAndNewlines), password); if m.session != nil { password = "" } }
                    }.disabled(phone.isEmpty || password.isEmpty || m.working).accessibilityIdentifier("operatorSignIn")
                }.operatorCard().padding(.horizontal, 16)
            }
        }.scrollDismissesKeyboard(.interactively)
    }
    var dashboard: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 14) {
                        PageHeader(title: m.role.title)
                        VStack(alignment: .leading, spacing: 14) {
                            if tab == 0 { home }
                            if tab == 1 { orders(m.orders) }
                            if tab == 2 { if m.role == .merchant { products } else { driverEarnings } }
                            if tab == 3 { account }
                        }.padding(.horizontal, 16).padding(.bottom, 16)
                    }
                }.refreshable { await m.refresh(); if tab == 2 && m.role == .driver { await m.refreshStatement() } }
                HStack(spacing: 4) {
                    ForEach(dashboardTabs.indices, id: \.self) { i in
                        Button { tab = i } label: {
                            VStack(spacing: 5) {
                                Image(systemName: dashboardTabs[i].1).font(.system(size: 16, weight: .semibold)).frame(width: 33, height: 33)
                                    .background(tab == i ? Color.tint : Color.bg, in: Circle())
                                Text(dashboardTabs[i].0).font(.tj(12, tab == i))
                            }.frame(maxWidth: .infinity).foregroundColor(tab == i ? .brand : .muted)
                        }.buttonStyle(.plain)
                    }
                }.operatorCard().padding(.horizontal, 14).padding(.bottom, 4)
            }.toolbar(.hidden, for: .navigationBar)
        }
    }
    @ViewBuilder var home: some View {
        Text("أهلاً " + (m.report?.store ?? m.session?.profile.name ?? "")).font(.tj(22, true)).foregroundColor(.ink)
        if let a = m.announcement, dismissedID != a.id, let expiry = a.expiration, expiry > Date() {
            HStack(spacing: 10) {
                Image(systemName: "megaphone.fill").accessibilityHidden(true)
                Text(a.body).font(.tj(14, true)).frame(maxWidth: .infinity, alignment: .leading)
                Button { dismissedID = a.id } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("إغلاق الإعلان")
            }.foregroundColor(.brand).padding(.leading, 12).background(Color.tint, in: RoundedRectangle(cornerRadius: 12))
            .task(id: a.id) {
                try? await Task.sleep(nanoseconds: UInt64(max(0, expiry.timeIntervalSinceNow) * 1_000_000_000))
                if !Task.isCancelled, m.announcement?.id == a.id { m.announcement = nil }
            }
        }
        if m.role == .driver {
            Toggle(isOn: Binding(get: { m.online }, set: { next in Task { await m.setOnline(next) } })) {
                Label(m.online ? "متصل" : "غير متصل", systemImage: "antenna.radiowaves.left.and.right").font(.tj(17, true))
            }.operatorCard().tint(.brand).disabled(m.working || (!m.ordersAvailable && !m.online))
        }
        metrics
        Text(m.role == .merchant ? "الطلبات الحالية" : "التوصيلات الحالية").font(.tj(19, true))
        if let active = m.active { orderCard(active) }
        else if m.role == .merchant { orders(m.orders.filter { !$0.closed }) }
        else if m.online && !m.resting { orders(m.orders.filter { $0.status == "ready" && ($0.driver_id == nil) }) }
        else if m.resting { Text("أنت في استراحة").font(.tj(15)).operatorCard() }
        else { Text("فعّل الاتصال لعرض التوصيلات المتاحة").font(.tj(15)).operatorCard() }
    }
    var metrics: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("الطلبات اليوم").font(.tj(13)).foregroundColor(.muted)
                Text(m.report?.today.map { String($0.n) } ?? "–").font(.tj(24, true))
            }.operatorCard()
            VStack(alignment: .leading, spacing: 6) {
                Text(m.role == .merchant ? "مبيعات اليوم" : "أرباح اليوم").font(.tj(13)).foregroundColor(.muted)
                Text((m.report?.today?.sales ?? m.report?.today?.pay).map(money) ?? "–").font(.tj(20, true))
            }.operatorCard()
        }
    }
    var driverEarnings: some View {
        VStack(alignment: .leading, spacing: 12) {
            metrics
            if let s = m.statement {
                VStack(alignment: .leading, spacing: 10) {
                    Text("كشف الأرباح").font(.tj(20, true))
                    statementRow("الرصيد المتاح", s.balance)
                    statementRow("إجمالي الأرباح", s.earned)
                    statementRow("السحوبات قيد المراجعة", s.pending)
                    statementRow("المسحوب", s.withdrawn)
                }.operatorCard()
                Text("التوصيلات الأخيرة").font(.tj(19, true))
                ForEach(Array(s.orders.prefix(15))) { entry in
                    HStack {
                        Text("طلب #\(entry.id) · " + (entry.store ?? "المتجر")).font(.tj(14, true))
                        Spacer()
                        if let payout = entry.payout { Text(money(payout)).font(.tj(14, true)).foregroundColor(.brand) }
                    }.operatorCard()
                }
            } else {
                Text("اسحب للتحديث لعرض كشف الأرباح").font(.tj(14)).foregroundColor(.muted).operatorCard()
            }
        }.task { await m.refreshStatement() }
    }
    func statementRow(_ title: String, _ amount: Double) -> some View {
        HStack { Text(title).font(.tj(14)); Spacer(); Text(money(amount)).font(.tj(14, true)).foregroundColor(.brand) }
    }
    @ViewBuilder func orders(_ list: [OperatorOrder]) -> some View {
        if list.isEmpty {
            if m.loading { ProgressView().frame(maxWidth: .infinity).padding() }
            else { Text("لا توجد طلبات هنا").font(.tj(15)).foregroundColor(.muted).operatorCard() }
        }
        ForEach(list) { orderCard($0) }
    }
    func orderCard(_ o: OperatorOrder) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("طلب #\(o.id)").font(.tj(19, true)).foregroundColor(.ink)
                Spacer()
                Text(o.statusLabel).font(.tj(12, true)).padding(.horizontal, 10).padding(.vertical, 7).background(Color.tint, in: Capsule()).foregroundColor(.brand)
            }
            Text(o.store_name).font(.tj(16, true))
            if m.role == .merchant || o.driver_id == m.session?.profile.id {
                if let address = o.address, !address.isEmpty { Label(address, systemImage: "mappin").font(.tj(14)).foregroundColor(.muted) }
                if let note = o.note, !note.isEmpty { Text(note).font(.tj(14)).foregroundColor(.muted) }
            }
            ForEach((o.items ?? []).indices, id: \.self) { index in
                if let line = o.items?[index] {
                    HStack {
                        Text("\(line.n) × \(line.q)").font(.tj(14))
                        Spacer()
                        if let price = line.p { Text(money(price * Double(line.q))).font(.tj(13)) }
                    }
                }
            }
            Text(money(o.total)).font(.tj(17, true)).foregroundColor(.brand)
            if let name = o.driver_name, m.role == .merchant {
                Label(name, systemImage: "bicycle").font(.tj(14, true))
                if let p = o.driver_phone, p.allSatisfy(\.isNumber), let url = URL(string: "tel:" + p) { Link("اتصل بالسائق", destination: url).font(.tj(14, true)) }
            }
            if !o.closed { if m.role == .merchant { MerchantOrderActions(order: o) } else { DriverOrderActions(order: o) } }
        }.operatorCard()
    }
    var products: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("المنتجات (\(m.products.count))").font(.tj(20, true))
            OperatorButton(title: "إضافة منتج", icon: "plus.circle") { editProduct = ProductDraft(p: nil) }.disabled(m.working)
            ForEach(m.products) { p in
                VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Img(src: p.image).frame(width: 54, height: 54).clipped().cornerRadius(10)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.name).font(.tj(16, true))
                        Text("المخزون: \(p.stock ?? 0)").font(.tj(13)).foregroundColor(.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(money(p.price)).font(.tj(14, true)).foregroundColor(.brand)
                        if let was = p.old_price { Text(money(was)).font(.tj(12)).strikethrough().foregroundColor(.muted) }
                    }
                }
                HStack(spacing: 14) {
                    Button("تعديل") { editProduct = ProductDraft(p: p) }
                    Button(p.active == false ? "تفعيل" : "إيقاف") { Task { await productStock(p, delta: 0, active: p.active == false) } }
                    Spacer()
                    Button { Task { await productStock(p, delta: -1) } } label: { Image(systemName: "minus.circle") }.disabled((p.stock ?? 0) <= 0).accessibilityLabel("خفض المخزون")
                    Button { Task { await productStock(p, delta: 1) } } label: { Image(systemName: "plus.circle") }.accessibilityLabel("زيادة المخزون")
                    Button(role: .destructive) { deleteProduct = p } label: { Image(systemName: "trash") }.accessibilityLabel("حذف المنتج")
                }.font(.tj(14, true)).foregroundColor(.brand).buttonStyle(.plain).disabled(m.working)
                }.operatorCard()
            }
        }
    }
    private func productStock(_ p: OperatorProduct, delta: Int, active: Bool? = nil) async {
        await m.saveProduct(id: p.id, name: p.name, price: p.price, stock: max(0, (p.stock ?? 0) + delta),
                            active: active ?? p.active ?? true, oldPrice: p.old_price, category: p.pcat ?? "", image: nil)
    }
    var account: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("حسابي").font(.tj(23, true)); Text(m.session?.profile.name ?? "").font(.tj(18, true))
            if let phone = m.session?.profile.phone { Text(phone).font(.tj(15)) }
            if let vehicle = m.session?.profile.vehicle { Text(vehicle).font(.tj(15)) }
            if m.role == .merchant {
                OperatorButton(title: "إعدادات المتجر", icon: "gearshape") {
                    Task { await m.refreshMerchantSettings(); settingsSheet = m.merchantSettings != nil }
                }.disabled(m.working || m.isPreview)
            }
            if m.role == .driver && m.online {
                Toggle("وضع الاستراحة", isOn: Binding(get: { m.resting }, set: { next in Task { await m.setResting(next) } }))
                    .font(.tj(15)).tint(.brand).disabled(m.working)
            }
            OperatorButton(title: "تسجيل الخروج", icon: "rectangle.portrait.and.arrow.left") { Task { await m.signOut(); tab = 0 } }
                .disabled(m.working)
        }.operatorCard()
    }
}
private struct MerchantSettingsEditor: View {
    @EnvironmentObject var m: OperatorModel
    @Environment(\.dismiss) private var dismiss
    let settings: MerchantSettings
    @State private var opens = ""
    @State private var closes = ""
    @State private var minimum = ""
    @State private var radius = ""
    @State private var closed = false
    @State private var busy = false
    @State private var feedback = ""
    private func validTime(_ value: String) -> Bool {
        value.isEmpty || value.range(of: "^([01][0-9]|2[0-3]):[0-5][0-9]$", options: .regularExpression) != nil
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("إعدادات استقبال الطلبات").font(.tj(22, true))
                Toggle("المتجر مغلق مؤقتاً", isOn: $closed).tint(.brand)
                Toggle("وضع الازدحام", isOn: $busy).tint(.brand)
                TextField("يفتح من (08:00)", text: $opens).operatorField()
                TextField("يغلق عند (23:00)", text: $closes).operatorField()
                TextField("الحد الأدنى للطلب (ر.س)", text: $minimum).keyboardType(.decimalPad).operatorField()
                TextField("نطاق التوصيل (كم، اختياري)", text: $radius).keyboardType(.decimalPad).operatorField()
                if !feedback.isEmpty { Text(feedback).font(.tj(14)).foregroundColor(.brand) }
                OperatorButton(title: "حفظ الإعدادات", icon: "checkmark") { save() }.disabled(m.working)
                Button("إلغاء") { dismiss() }.font(.tj(15)).foregroundColor(.brand)
            }.operatorCard().padding(16)
        }.background(Color.bg.ignoresSafeArea()).scrollDismissesKeyboard(.interactively)
        .onAppear {
            opens = String((settings.open_from ?? "").prefix(5)); closes = String((settings.open_to ?? "").prefix(5))
            minimum = String(settings.min_order ?? 0); radius = settings.zone_km.map { String($0) } ?? ""
            closed = settings.closed; busy = settings.busy
        }
    }
    private func save() {
        guard validTime(opens), validTime(closes), let minOrder = Double(minimum), minOrder.isFinite, minOrder >= 0,
              radius.isEmpty || (Double(radius).map { $0.isFinite && $0 > 0 } ?? false) else {
            feedback = "راجع الوقت والقيم قبل الحفظ."; return
        }
        let fields: [String: Any] = ["p_open_from": opens.isEmpty ? NSNull() as Any : opens as Any,
            "p_open_to": closes.isEmpty ? NSNull() as Any : closes as Any,
            "p_closed": closed, "p_busy": busy, "p_min_order": minOrder,
            "p_zone_km": Double(radius).map { $0 as Any } ?? NSNull()]
        Task {
            if await m.change("merchant_set_store_settings", fields, reload: false) { await m.refreshMerchantSettings(); dismiss() }
            else { feedback = "لم يُؤكّد الحفظ. أعد تحميل الإعدادات قبل المحاولة مجدداً." }
        }
    }
}
private struct ProductDraft: Identifiable {
    let id = UUID()
    let p: OperatorProduct?
}
private struct MerchantProductEditor: View {
    @EnvironmentObject var m: OperatorModel
    @Environment(\.dismiss) private var dismiss
    let draft: ProductDraft
    @State private var name = ""
    @State private var price = ""
    @State private var old = ""
    @State private var stock = ""
    @State private var category = ""
    @State private var active = true
    @State private var failed = false
    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (Double(price).map { $0.isFinite && $0 > 0 } ?? false) && (Int(stock).map { $0 >= 0 } ?? false) &&
        (old.isEmpty || (Double(old).map { $0.isFinite && $0 > 0 } ?? false))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(draft.p == nil ? "إضافة منتج" : "تعديل المنتج").font(.tj(22, true))
                TextField("اسم المنتج", text: $name).operatorField()
                TextField("السعر (ر.س)", text: $price).keyboardType(.decimalPad).operatorField()
                TextField("السعر السابق (اختياري)", text: $old).keyboardType(.decimalPad).operatorField()
                TextField("المخزون", text: $stock).keyboardType(.numberPad).operatorField()
                TextField("التصنيف", text: $category).operatorField()
                Toggle("متاح للعملاء", isOn: $active).font(.tj(15))
                if failed { Text("تعذر حفظ المنتج. حاول مجدداً.").font(.tj(14)).foregroundColor(.brand) }
                OperatorButton(title: "حفظ", icon: "checkmark") {
                    guard ready, let amount = Double(price), let count = Int(stock) else { return }
                    Task {
                        if await m.saveProduct(id: draft.p?.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines), price: amount,
                                               stock: count, active: active, oldPrice: Double(old), category: category.trimmingCharacters(in: .whitespacesAndNewlines), image: nil) {
                            dismiss()
                        } else { failed = true }
                    }
                }.disabled(!ready || m.working)
                Button("إلغاء") { dismiss() }.font(.tj(15)).foregroundColor(.brand)
            }.operatorCard().padding(16)
        }.background(Color.bg.ignoresSafeArea()).scrollDismissesKeyboard(.interactively)
        .onAppear {
            if let p = draft.p {
                name = p.name; price = String(p.price); old = p.old_price.map { String($0) } ?? ""
                stock = String(p.stock ?? 0); category = p.pcat ?? ""; active = p.active ?? true
            } else { stock = "0" }
        }
    }
}
private struct MerchantOrderActions: View {
    @EnvironmentObject var m: OperatorModel
    let order: OperatorOrder
    @State private var rejecting = false
    let reasons = ["نفدت أصناف من الطلب", "المتجر مغلق الآن", "وقت التحضير طويل حالياً", "سبب آخر"]
    var body: some View {
        if order.isNew {
            HStack {
                OperatorButton(title: "قبول الطلب", icon: "checkmark") { Task { await m.acceptMerchant(order) } }.disabled(m.working)
                Button("رفض") { rejecting = true }.font(.tj(15, true)).foregroundColor(.brand).disabled(m.working)
            }.confirmationDialog("اختر سبب الرفض", isPresented: $rejecting, titleVisibility: .visible) {
                ForEach(reasons, id: \.self) { reason in
                    Button(reason, role: .destructive) {
                        Task { await m.change("merchant_reject_order", ["p_order": order.id, "p_reason": reason]) }
                    }
                }
                Button("إلغاء", role: .cancel) {}
            }
        } else if order.status == "preparing" {
            OperatorButton(title: "جاهز للاستلام", icon: "checkmark.circle") {
                Task { await m.change("set_order_status2", ["p_order": order.id, "p_status": "ready"]) }
            }.disabled(m.working)
        }
    }
}
private struct DriverOrderActions: View {
    @EnvironmentObject var m: OperatorModel
    let order: OperatorOrder
    @State private var confirmDelivery = false
    var body: some View {
        VStack(spacing: 8) {
            if m.online && !m.resting && m.active == nil && order.status == "ready" && order.driver_id == nil {
                OperatorButton(title: "قبول التوصيلة", icon: "checkmark") {
                    Task { await m.change(m.offerID == order.id ? "accept_offer" : "claim_order2", ["p_order": order.id]) }
                }.disabled(m.working)
            }
            if order.driver_id == m.session?.profile.id {
                if order.picked_up_at == nil {
                    OperatorMapLinks(title: "المتجر", lat: order.store_lat, lng: order.store_lng)
                    if order.arrived_store_at == nil {
                        OperatorButton(title: "وصلت المتجر", icon: "location") { Task { await m.change("driver_arrived_store", ["p_order": order.id]) } }.disabled(m.working)
                    } else {
                        OperatorButton(title: "استلمت الطلب", icon: "shippingbox") {
                            Task {
                                if await m.change("driver_picked_up", ["p_order": order.id], reload: false) {
                                    await m.change("set_order_status2", ["p_order": order.id, "p_status": "on_the_way"])
                                }
                            }
                        }.disabled(m.working)
                    }
                } else {
                    OperatorMapLinks(title: "العميل", lat: order.dest_lat, lng: order.dest_lng)
                    OperatorButton(title: "تأكيد التسليم", icon: "checkmark.circle") { confirmDelivery = true }.disabled(m.working)
                        .confirmationDialog("هل سلّمت الطلب للعميل؟", isPresented: $confirmDelivery, titleVisibility: .visible) {
                            Button("تأكيد التسليم") { Task { await m.change("confirm_delivery3", ["p_order": order.id]) } }
                            Button("إلغاء", role: .cancel) {}
                        }
                }
            }
        }
    }
}
private struct OperatorMapLinks: View {
    let title: String
    let lat: Double?
    let lng: Double?
    var body: some View {
        if let lat, let lng, CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lng)) {
            HStack(spacing: 16) {
                Button("خرائط Apple") {
                    let item = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: lat, longitude: lng)))
                    item.name = title
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
                }.buttonStyle(.plain)
                if let href = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat)%2C\(lng)") { Link("خرائط Google", destination: href) }
            }.font(.tj(14, true)).foregroundColor(.brand)
        }
    }
}
private struct OperatorButton: View {
    let title: String
    let icon: String
    let onTap: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: onTap) {
            Label(title, systemImage: icon).font(.tj(15, true)).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 44).background(Color.brand.opacity(enabled ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
}
private extension View {
    func operatorCard() -> some View {
        padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.line, lineWidth: 1))
    }
    func operatorField() -> some View {
        font(.tj(16)).padding(14).background(Color.bg, in: RoundedRectangle(cornerRadius: 12))
    }
}

#endif
