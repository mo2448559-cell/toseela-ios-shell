import SwiftUI
struct StoreView: View {
    let name: String
    @EnvironmentObject var cart: Cart
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) var dismiss
    @State private var prods: [Product] = []
    @State private var loading = true
    @State private var showCart = false
    var groups: [(String, [Product])] {
        var order: [String] = []
        var map: [String: [Product]] = [:]
        for p in prods {
            let c = p.cat ?? ""
            if map[c] == nil { order.append(c); map[c] = [] }
            map[c]?.append(p)
        }
        return order.map { ($0, map[$0] ?? []) }
    }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: name, onBack: { dismiss() })
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if loading { ProgressView().frame(maxWidth: .infinity).padding(40) }
                    ForEach(groups, id: \.0) { g in
                        if g.0 != "" { Text(g.0).font(.tj(18, true)).foregroundColor(.ink).padding(.top, 8) }
                        ForEach(g.1) { p in row(p) }
                    }
                    Color.clear.frame(height: cart.count > 0 ? 200 : 130)
                }.padding(16)
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationBarHidden(true)
        .sheet(isPresented: $showCart) { CartView().environmentObject(cart).environmentObject(session).environment(\.layoutDirection, .rightToLeft) }
        .task {
            if let r = try? await Api.rpc("list_products3", ["p_store": name], as: [Product].self) { prods = r }
            loading = false
            if UserDefaults.standard.bool(forKey: "addDemo"), let f = prods.first { cart.add(f, store: name); if prods.count > 1 { cart.add(prods[1], store: name) }; cart.add(f, store: name) }
            if UserDefaults.standard.bool(forKey: "showCart") { try? await Task.sleep(nanoseconds: 500_000_000); showCart = true }
        }
    }
    func row(_ p: Product) -> some View {
        HStack(spacing: 12) {
            Img(src: p.img).frame(width: 74, height: 74).clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 3) {
                Text(p.n).font(.tj(16, true)).foregroundColor(.ink)
                HStack(spacing: 6) {
                    if let o = p.old { Text(money(o)).font(.tj(12)).strikethrough().foregroundColor(.muted) }
                    Text(money(p.p)).font(.tj(15, true)).foregroundColor(.brand)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let q = cart.lines[p.id]?.qty, cart.store == name {
                HStack(spacing: 10) {
                    stepBtn("plus") { cart.change(p.id, 1) }
                    Text("\(q)").font(.tj(16, true)).frame(minWidth: 20)
                    stepBtn("minus") { cart.change(p.id, -1) }
                }
            } else {
                Button { cart.add(p, store: name) } label: {
                    Text("أضف").font(.tj(14, true)).foregroundColor(.white)
                        .padding(.horizontal, 22).padding(.vertical, 10).background(Color.brand).clipShape(Capsule())
                }.accessibilityIdentifier("addProduct-\(p.id)")
            }
        }
        .padding(10).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: Color.brandD.opacity(0.06), radius: 6, y: 3)
    }
    func stepBtn(_ icon: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundColor(.brand)
                .frame(width: 34, height: 34).background(Color.tint).clipShape(RoundedRectangle(cornerRadius: 11))
        }
    }
}
struct CartView: View {
    @EnvironmentObject var cart: Cart
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            if UserDefaults.standard.bool(forKey: "demoCheckout") { CheckoutView(onDone: { dismiss() }) } else { cartBody }
        }
    }
    var cartBody: some View {
        VStack(spacing: 0) {
            PageHeader(title: cart.store.isEmpty ? "السلة" : "سلة " + cart.store, onBack: { dismiss() })
            ScrollView {
                VStack(spacing: 10) {
                    if cart.lines.isEmpty { Text("السلة فارغة").font(.tj(15)).foregroundColor(.muted).padding(40) }
                    ForEach(cart.lines.keys.sorted(), id: \.self) { id in
                        if let l = cart.lines[id] { line(id, l) }
                    }
                    if !cart.lines.isEmpty { summary }
                }.padding(16)
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationBarHidden(true)
    }
    func line(_ id: Int, _ l: (name: String, price: Double, qty: Int)) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(l.name).font(.tj(16, true)).foregroundColor(.ink)
                Text(money(l.price)).font(.tj(14, true)).foregroundColor(.brand)
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Button { cart.change(id, 1) } label: { sb("plus") }
                Text("\(l.qty)").font(.tj(16, true)).frame(minWidth: 20)
                Button { cart.change(id, -1) } label: { sb("minus") }
            }
        }
        .padding(14).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
    }
    func sb(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundColor(.brand)
            .frame(width: 34, height: 34).background(Color.tint).clipShape(RoundedRectangle(cornerRadius: 11))
    }
    var summary: some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                HStack { Text("المجموع الفرعي").font(.tj(15)); Spacer(); Text(money(cart.total)).font(.tj(15)) }
                Text("سجّل دخولك عند إكمال الطلب لاختيار العنوان وحساب التوصيل").font(.tj(13)).foregroundColor(.muted).multilineTextAlignment(.center)
            }
            .padding(16).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
            NavigationLink(destination: Gate(onDone: { dismiss() })) {
                Text("متابعة وإكمال الطلب").font(.tj(17, true)).foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
            }.accessibilityIdentifier("checkoutContinue")
        }.padding(.top, 8)
    }
}
