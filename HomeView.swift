import SwiftUI
struct HomeView: View {
    @State private var stores: [Store] = []
    @State private var cat = ""
    @State private var q = ""
    @State private var loading = true
    @State private var path: [String] = []
    var cats: [String] { Array(Set(stores.compactMap { $0.category })).sorted() }
    var shown: [Store] {
        stores.filter { (cat.isEmpty || $0.category == cat) && (q.isEmpty || $0.store_name.contains(q)) }
    }
    var body: some View {
        NavigationStack(path: $path) {
        ScrollView {
            VStack(spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 14) {
                    Text("التصنيفات").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            chip("الكل", cat.isEmpty) { cat = "" }
                            ForEach(cats, id: \.self) { c in chip(c, cat == c) { cat = c } }
                        }
                    }
                    Text("المتاجر (\(shown.count))").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    if loading { ProgressView().frame(maxWidth: .infinity).padding(40) }
                    ForEach(shown) { s in NavigationLink(destination: StoreView(name: s.store_name)) { StoreCard(s: s) }.buttonStyle(.plain) }
                }.padding(16)
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .navigationDestination(for: String.self) { StoreView(name: $0) }
        }
        .task { await load(); if let s = UserDefaults.standard.string(forKey: "startStore") { path.append(s) } }
    }
    var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("توصيله").font(.title.bold()).foregroundColor(.white)
            Text("أهلاً ضيف · التوصيل خلال ٣٠ د.").font(.caption).foregroundColor(.white.opacity(0.85))
            Text("الموقع الحالي · الرياض ▾").font(.caption).foregroundColor(.white.opacity(0.85))
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.muted)
                TextField("ابحث عن مطعم أو بقالة", text: $q)
            }
            .padding(12).background(Color.white).cornerRadius(14).padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.top, 60).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.brandL, .brandD], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedCorner(r: 24))
        .ignoresSafeArea(edges: .top)
    }
    func chip(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.subheadline.weight(on ? .bold : .regular))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(on ? Color.tint : Color.white)
                .foregroundColor(on ? .brand : .primary)
                .overlay(Capsule().stroke(on ? Color.brand : Color.line, lineWidth: 1.5))
                .clipShape(Capsule())
        }
    }
    func load() async {
        do { stores = try await Api.rpc("list_stores3", as: [Store].self) } catch { print("load error", error) }
        loading = false
    }
}
struct RoundedCorner: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: r, height: r)).cgPath)
    }
}
struct StoreCard: View {
    let s: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let u = dataImage(s.image) { Image(uiImage: u).resizable().scaledToFill() }
                    else { Color(hex: 0xF3E7D3) }
                }.frame(height: 170).clipped()
                Text(s.open == false ? "مغلق" : "مفتوح").font(.caption.bold()).foregroundColor(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(s.open == false ? Color.gray : Color.brand).cornerRadius(12).padding(10)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(s.store_name + (s.verified == true ? " ✓" : "")).font(.headline)
                Text(s.category ?? "").font(.footnote).foregroundColor(.muted)
                HStack(spacing: 6) {
                    if let e = s.eta_min { Text("⏱ \(e) د") }
                    if let f = s.delivery_fee { Text(f == 0 ? "توصيل مجاني" : "توصيل \(Int(f)) ر.س") }
                }.font(.footnote).foregroundColor(.muted)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.white).cornerRadius(18).shadow(color: Color.brandD.opacity(0.08), radius: 10, y: 4)
    }
}
