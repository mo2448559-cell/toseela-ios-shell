import SwiftUI
final class HomeModel: ObservableObject {
    @Published var stores: [Store] = []
    @Published var promos: [Promo] = []
    @Published var top: [TopProduct] = []
    @Published var offers: [Offer] = []
    @Published var loading = true
    func load() async {
        if let s = try? await Api.rpc("list_stores3", as: [Store].self) { stores = s }
        loading = false
        if let p = try? await Api.rpc("list_home_content", ["p_kind": "promo"], as: [Promo].self) { promos = p.filter { ($0.image ?? "") != "" } }
        if let t = try? await Api.rpc("top_products", as: [TopProduct].self) { top = t }
        var out: [Offer] = []
        for s in stores.filter({ $0.open != false }).prefix(4) {
            if out.count >= 4 { break }
            if let ps = try? await Api.rpc("list_products3", ["p_store": s.store_name], as: [Product].self) {
                for p in ps where (p.old ?? 0) > p.p && (p.stock ?? 1) > 0 {
                    if out.count < 4 { out.append(Offer(id: p.id, store: s.store_name, p: p)) }
                }
            }
        }
        offers = out
    }
}
struct CustomerAnnouncement: Decodable, Identifiable {
    let id: Int
    let body: String
    let at: String

    var expiresAt: Date? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = parser.date(from: at) { return date.addingTimeInterval(48 * 60 * 60) }
        parser.formatOptions = [.withInternetDateTime]
        return parser.date(from: at)?.addingTimeInterval(48 * 60 * 60)
    }
}
struct City: Decodable, Identifiable { let id: Int; let name: String; let lat: Double?; let lng: Double? }
struct HomeView: View {
    var goStores: () -> Void
    var goOffers: () -> Void
    @EnvironmentObject var cart: Cart
    @EnvironmentObject var session: Session
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("dismissedCustomerAnnouncementID") private var dismissedAnnouncementID = 0
    @State private var announcement: CustomerAnnouncement?
    @StateObject private var m = HomeModel()
    @State private var city = UserDefaults.standard.string(forKey: "city") ?? "الرياض"
    @State private var cities: [City] = []
    @State private var showCities = false
    @State private var cat = ""
    @State private var q = ""
    @State private var path: [String] = []
    var cats: [String] { Array(Set(m.stores.compactMap { $0.category })).sorted() }
    var shown: [Store] { m.stores.filter { (cat.isEmpty || $0.category == cat) && (q.isEmpty || $0.store_name.contains(q)) } }
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HomeHeader(q: $q, city: city, pickCity: { showCities = true })
                    VStack(alignment: .leading, spacing: 18) {
                        if let announcement, !announcement.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           announcement.id != dismissedAnnouncementID,
                           let expiresAt = announcement.expiresAt, expiresAt > Date() {
                            announcementBanner(announcement)
                                .task(id: announcement.id) {
                                    let seconds = max(0, expiresAt.timeIntervalSinceNow)
                                    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                                    guard !Task.isCancelled, self.announcement?.id == announcement.id else { return }
                                    self.announcement = nil
                                }
                        }
                        Text("أهلاً " + (session.name.isEmpty ? "ضيف" : session.name))
                            .font(.tj(14)).foregroundColor(.muted).frame(maxWidth: .infinity, alignment: .leading)
                        if !m.promos.isEmpty { Carousel(promos: m.promos) { s in if let s = s, s != "" { path.append(s) } } }
                        if !m.top.isEmpty { topSection }
                        catSection
                        if !m.offers.isEmpty { offersSection }
                        storesSection
                        Color.clear.frame(height: 120)
                    }.padding(.horizontal, 16).padding(.top, 14)
                }
            }
            .background(Color.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .navigationDestination(for: String.self) { StoreView(name: $0) }
        }
        .task { await m.load(); if let s = UserDefaults.standard.string(forKey: "startStore") { path.append(s) }; if UserDefaults.standard.bool(forKey: "demoCities") { showCities = true } }
        .task(id: session.token) { await loadAnnouncement() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { Task { await loadAnnouncement() } }
        }
        .sheet(isPresented: $showCities) {
            VStack(spacing: 0) {
                Text("اختر مدينتك").font(.tj(18, true)).foregroundColor(.ink).padding(18).frame(maxWidth: .infinity, alignment: .leading)
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(cities) { c in
                            Button { city = c.name; UserDefaults.standard.set(c.name, forKey: "city"); showCities = false } label: {
                                HStack {
                                    Text(c.name).font(.tj(16, c.name == city)).foregroundColor(.ink)
                                    Spacer()
                                    if c.name == city { Image(systemName: "checkmark").foregroundColor(.brand) }
                                }
                                .padding(14).background(c.name == city ? Color.tint : Color.white).clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.name == city ? Color.brand : Color.line))
                            }
                        }
                    }.padding(.horizontal, 16)
                }
            }
            .background(Color.bg.ignoresSafeArea())
            .environment(\.layoutDirection, .rightToLeft)
            .presentationDetents([.medium])
            .task { if let r = try? await Api.rpc("list_cities2", as: [City].self) { cities = r } }
        }
    }
    @MainActor private func loadAnnouncement() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "demoAnnouncement") {
            let fixtureID = UserDefaults.standard.object(forKey: "demoAnnouncementID") as? Int ?? -1
            announcement = CustomerAnnouncement(id: fixtureID, body: "تحديث تجريبي لخدمة التوصيل", at: ISO8601DateFormatter().string(from: Date()))
            return
        }
        #endif
        let token = session.token
        guard !token.isEmpty else { announcement = nil; return }
        if let incoming = try? await Api.rpc("get_announcements", ["p_token": token], as: [CustomerAnnouncement].self),
           !Task.isCancelled, session.token == token {
            announcement = incoming.first
        }
    }
    private func announcementBanner(_ item: CustomerAnnouncement) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "megaphone.fill").accessibilityHidden(true)
            Text(item.body).font(.tj(14, true)).frame(maxWidth: .infinity, alignment: .leading)
            Button { dismissedAnnouncementID = item.id } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("إغلاق الإعلان")
        }
        .foregroundColor(.brand).padding(.leading, 12).padding(.vertical, 4)
        .background(Color.tint, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.brand, lineWidth: 1))
        .accessibilityIdentifier("customerAnnouncement")
    }
    var topSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("الأكثر طلباً").font(.tj(20, true)).foregroundColor(.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) { ForEach(m.top) { t in TopCard(t: t) } }
            }
        }
    }
    var catSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("التصنيفات").font(.tj(20, true)).foregroundColor(.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    CatCircle(title: "الكل", url: nil, on: cat.isEmpty) { cat = "" }
                    ForEach(cats, id: \.self) { c in CatCircle(title: c, url: catURL(c), on: cat == c) { cat = c } }
                }
            }
        }
    }
    var offersSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("أفضل العروض").font(.tj(20, true)).foregroundColor(.ink)
            OffersGrid(offers: m.offers) { s in path.append(s) }
        }
    }
    var storesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("المتاجر (\(shown.count))").font(.tj(20, true)).foregroundColor(.ink)
            if m.loading { ProgressView().frame(maxWidth: .infinity).padding(30) }
            ForEach(shown) { s in
                NavigationLink(value: s.store_name) { StoreCard(s: s) }.buttonStyle(.plain)
            }
        }
    }
}
struct HomeHeader: View {
    @Binding var q: String
    let city: String
    let pickCity: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                (Text("توص").foregroundColor(.white) + Text("يله").foregroundColor(.champagne)).font(.tj(34, true))
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "clock").font(.system(size: 12, weight: .semibold))
                    Text("التوصيل خلال ٣٠ د.").font(.tj(13, true)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundColor(.brandD).padding(.horizontal, 14).padding(.vertical, 9).background(Color.white).clipShape(Capsule())
                Image(systemName: "heart").font(.system(size: 18)).foregroundColor(.white)
                    .frame(width: 46, height: 46).background(Color.white.opacity(0.16)).clipShape(Circle())
            }
            Button(action: pickCity) {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 14))
                    Text("الموقع الحالي · " + city + " ▾").font(.tj(14))
                }.foregroundColor(.white)
            }.buttonStyle(.plain).accessibilityLabel("اختر مدينتك، الموقع الحالي: " + city)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(.muted)
                TextField("ابحث عن مطعم أو بقالة", text: $q).font(.tj(16))
            }
            .padding(.horizontal, 18).padding(.vertical, 16).background(Color.white).cornerRadius(24).padding(.top, 4)
        }
        .padding(.horizontal, 16).padding(.top, 58).padding(.bottom, 18)
        .background(GradBG())
    }
}
struct Carousel: View {
    let promos: [Promo]
    var go: (String?) -> Void
    @State private var idx = 0
    var body: some View {
        VStack(spacing: 10) {
            TabView(selection: $idx) {
                ForEach(Array(promos.enumerated()), id: \.offset) { i, p in
                    GeometryReader { area in
                        ZStack(alignment: .bottomLeading) {
                            Img(src: p.image).frame(width: area.size.width, height: area.size.height).clipped()
                            LinearGradient(colors: [.clear, Color.black.opacity(0.66)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(p.title ?? "").font(.tj(20, true)).foregroundColor(.white)
                                    .multilineTextAlignment(.leading).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                Text("اطلب الآن").font(.tj(13, true)).foregroundColor(.brandD)
                                    .padding(.horizontal, 18).padding(.vertical, 8).background(Color.white).clipShape(Capsule())
                            }.frame(width: max(0, area.size.width - 36), alignment: .leading).padding(18)
                        }.frame(width: area.size.width, height: area.size.height).clipShape(RoundedRectangle(cornerRadius: 26))
                        .contentShape(Rectangle()).onTapGesture { go(p.store) }
                    }.tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never)).frame(height: 280)
            HStack(spacing: 6) {
                ForEach(0..<min(promos.count, 8), id: \.self) { i in
                    Capsule().fill(i == idx ? Color.brand : Color.brand.opacity(0.2)).frame(width: i == idx ? 26 : 8, height: 8)
                }
            }
        }
    }
}
struct TopCard: View {
    let t: TopProduct
    @EnvironmentObject var cart: Cart
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Img(src: t.img).frame(width: 200, height: 140).clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(t.n).font(.tj(16, true)).foregroundColor(.ink).lineLimit(1)
                Text(t.s ?? "").font(.tj(13)).foregroundColor(.muted).lineLimit(1)
                HStack {
                    Text(money(t.p)).font(.tj(16, true)).foregroundColor(.ink)
                    Spacer()
                    Button {
                        cart.add(Product(id: t.id, n: t.n, p: t.p, old: nil, img: t.img, stock: nil, cat: nil), store: t.s ?? "")
                    } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                            .frame(width: 38, height: 38).background(Color.brand).clipShape(Circle())
                    }
                }
            }.padding(12)
        }
        .frame(width: 200).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: Color.brandD.opacity(0.08), radius: 8, y: 4)
    }
}
struct CatCircle: View {
    let title: String
    let url: String?
    let on: Bool
    var tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 8) {
                ZStack {
                    if let u = url { Img(src: u).frame(width: 104, height: 104).clipShape(Circle()) }
                    else { Circle().fill(Color.brand).frame(width: 104, height: 104); Text(title).font(.tj(15, true)).foregroundColor(.white) }
                }
                .overlay(Circle().stroke(on ? Color.brand : Color.clear, lineWidth: 3))
                Text(title).font(.tj(14, on)).foregroundColor(on ? .brand : .ink)
            }
        }.buttonStyle(.plain)
    }
}
struct OffersGrid: View {
    let offers: [Offer]
    var open: (String) -> Void
    let pastels: [Color] = [Color(hex: 0xE3EEFB), Color(hex: 0xFFF1CC), Color(hex: 0xFCE4E8), Color(hex: 0xE4F4E8)]
    let accents: [Color] = [Color(hex: 0x1F5FBF), Color(hex: 0x8A6D00), Color(hex: 0xB0264A), Color(hex: 0x1E7A45)]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(Array(offers.enumerated()), id: \.offset) { i, o in
                OfferCard(o: o, bg: pastels[i % 4], ac: accents[i % 4]).onTapGesture { open(o.store) }
            }
        }
    }
}
struct OfferCard: View {
    let o: Offer
    let bg: Color
    let ac: Color
    var pct: Int { let old = o.p.old ?? 0; return old > 0 ? Int(((old - o.p.p) / old * 100).rounded()) : 0 }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Img(src: o.p.img).frame(width: 62, height: 62).clipShape(RoundedRectangle(cornerRadius: 12))
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("خصم").font(.tj(22, true)).foregroundColor(ac)
                    Text("\(pct)%").font(.tj(24, true)).foregroundColor(ac)
                }
            }
            Text(o.p.n).font(.tj(14)).foregroundColor(.ink).lineLimit(1)
            HStack(spacing: 6) {
                Text(money(o.p.p)).font(.tj(17, true)).foregroundColor(ac)
                if let old = o.p.old { Text(money(old)).font(.tj(12)).strikethrough().foregroundColor(.muted) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(bg).clipShape(RoundedRectangle(cornerRadius: 22))
    }
}
struct StoreCard: View {
    let s: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Img(src: s.image).frame(maxWidth: .infinity).frame(height: 170).clipped().opacity(s.open == false ? 0.5 : 1)
                Text(s.open == false ? "مغلق" : "مفتوح").font(.tj(12, true)).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(s.open == false ? Color.gray : Color.brand).clipShape(Capsule()).padding(10)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(s.store_name + (s.verified == true ? " ✓" : "")).font(.tj(17, true)).foregroundColor(.ink)
                Text(s.category ?? "").font(.tj(13)).foregroundColor(.muted)
                HStack(spacing: 6) {
                    if let e = s.eta_min { Text("⏱ \(e) د") }
                    if let f = s.delivery_fee { Text(f == 0 ? "توصيل مجاني" : "توصيل \(Int(f)) ر.س") }
                }.font(.tj(13)).foregroundColor(.muted)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: Color.brandD.opacity(0.08), radius: 10, y: 4)
    }
}
struct StoresListView: View {
    @StateObject private var m = HomeModel()
    @State private var q = ""
    var shown: [Store] { m.stores.filter { q.isEmpty || $0.store_name.contains(q) } }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PageHeader(title: "المتاجر")
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        HStack { Image(systemName: "magnifyingglass").foregroundColor(.muted); TextField("ابحث عن متجر", text: $q).font(.tj(16)) }
                            .padding(14).background(Color.white).cornerRadius(18)
                        if m.loading { ProgressView().padding(30) }
                        ForEach(shown) { s in NavigationLink(value: s.store_name) { StoreCard(s: s) }.buttonStyle(.plain) }
                        Color.clear.frame(height: 120)
                    }.padding(16)
                }
            }
            .background(Color.bg.ignoresSafeArea()).navigationBarHidden(true)
            .navigationDestination(for: String.self) { StoreView(name: $0) }
        }
        .task { await m.load() }
    }
}
struct OffersView: View {
    @StateObject private var m = HomeModel()
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                PageHeader(title: "العروض")
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if m.offers.isEmpty { Text(m.loading ? "جاري التحميل…" : "لا توجد عروض الآن").font(.tj(14)).foregroundColor(.muted).padding(40) }
                        else { OffersGrid(offers: m.offers) { _ in } }
                        Color.clear.frame(height: 120)
                    }.padding(16)
                }
            }
            .background(Color.bg.ignoresSafeArea()).navigationBarHidden(true)
        }
        .task { await m.load() }
    }
}
