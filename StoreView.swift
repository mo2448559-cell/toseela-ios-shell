import SwiftUI
struct StoreView: View {
    let name: String
    @EnvironmentObject var cart: Cart
    @State private var prods: [Product] = []
    @State private var loading = true
    @State private var showCart = false
    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 10) {
                    if loading { ProgressView().padding(40) }
                    ForEach(prods) { p in row(p) }
                    Color.clear.frame(height: 90)
                }.padding(16)
            }
            if cart.count > 0 && cart.store == name {
                Button { showCart = true } label: {
                    HStack {
                        Text("عرض السلة (\(cart.count))").bold()
                        Spacer()
                        Text(money(cart.total)).bold()
                    }
                    .foregroundColor(.white).padding(16)
                    .background(Color.brand).cornerRadius(18).padding(16)
                }
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCart) { CartView().environmentObject(cart).environment(\.layoutDirection, .rightToLeft) }
        .task {
            do { prods = try await Api.rpc("list_products3", ["p_store": name], as: [Product].self) } catch { print("prod error", error) }
            loading = false
            if UserDefaults.standard.bool(forKey: "addDemo"), let f = prods.first { cart.add(f, store: name); if prods.count > 1 { cart.add(prods[1], store: name) }; cart.add(f, store: name) }
            if UserDefaults.standard.bool(forKey: "showCart") { try? await Task.sleep(nanoseconds: 500_000_000); showCart = true }
        }
    }
    func row(_ p: Product) -> some View {
        HStack(spacing: 12) {
            Group {
                if let u = dataImage(p.img) { Image(uiImage: u).resizable().scaledToFill() } else { Color.tint }
            }.frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(p.n).font(.subheadline.bold())
                HStack(spacing: 6) {
                    Text(money(p.p)).font(.subheadline.bold()).foregroundColor(.brand)
                    if let o = p.old { Text(money(o)).font(.caption).strikethrough().foregroundColor(.muted) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let q = cart.lines[p.id]?.qty, cart.store == name {
                HStack(spacing: 8) {
                    stepBtn("minus") { cart.change(p.id, -1) }
                    Text("\(q)").bold().frame(minWidth: 18)
                    stepBtn("plus") { cart.change(p.id, 1) }
                }
            } else {
                Button { cart.add(p, store: name) } label: {
                    Text("إضافة").font(.footnote.bold()).foregroundColor(.white)
                        .padding(.horizontal, 14).padding(.vertical, 8).background(Color.brand).cornerRadius(10)
                }
            }
        }
        .padding(10).background(Color.white).cornerRadius(14)
        .shadow(color: Color.brandD.opacity(0.06), radius: 6, y: 3)
    }
    func stepBtn(_ icon: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Image(systemName: icon).font(.footnote.bold()).foregroundColor(.brand)
                .frame(width: 30, height: 30).background(Color.tint).cornerRadius(10)
        }
    }
}
struct CartView: View {
    @EnvironmentObject var cart: Cart
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(spacing: 0) {
            Text("سلتي").font(.title3.bold()).padding(.top, 20)
            Text(cart.store).font(.footnote).foregroundColor(.muted)
            if cart.lines.isEmpty { Spacer(); Text("السلة فارغة").foregroundColor(.muted); Spacer() }
            else {
                List {
                    ForEach(cart.lines.keys.sorted(), id: \.self) { id in
                        if let l = cart.lines[id] {
                            HStack {
                                Text(l.name).font(.subheadline)
                                Spacer()
                                Button { cart.change(id, -1) } label: { Image(systemName: "minus.circle").foregroundColor(.brand) }.buttonStyle(.plain)
                                Text("\(l.qty)").bold().frame(minWidth: 20)
                                Button { cart.change(id, 1) } label: { Image(systemName: "plus.circle").foregroundColor(.brand) }.buttonStyle(.plain)
                                Text(money(l.price * Double(l.qty))).font(.subheadline.bold()).frame(minWidth: 70, alignment: .trailing)
                            }
                        }
                    }
                }.listStyle(.plain)
                HStack { Text("المجموع").bold(); Spacer(); Text(money(cart.total)).bold().foregroundColor(.brand) }.padding(16)
                Text("رسوم التوصيل تُحسب عند إتمام الطلب").font(.caption).foregroundColor(.muted)
                Button { } label: {
                    Text("متابعة الطلب (يتطلب تسجيل الدخول)").bold().frame(maxWidth: .infinity).padding(14)
                        .background(Color.brand).foregroundColor(.white).cornerRadius(14)
                }.padding(16)
            }
        }.background(Color.bg.ignoresSafeArea())
    }
}
