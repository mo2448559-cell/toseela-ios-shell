import SwiftUI
@main
struct ToseelaApp: App {
    @StateObject private var cart = Cart()
    @StateObject private var session = Session()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(cart).environmentObject(session)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}
struct NavItem { let tag: Int; let title: String; let icon: String; let color: Color }
let navItems: [NavItem] = [
    NavItem(tag: 0, title: "الرئيسية", icon: "house.fill", color: Color(hex: 0xF4793B)),
    NavItem(tag: 1, title: "المتاجر", icon: "storefront.fill", color: Color(hex: 0x4FBF9F)),
    NavItem(tag: 2, title: "طلباتي", icon: "list.bullet.rectangle.fill", color: Color(hex: 0xF2C14E)),
    NavItem(tag: 3, title: "العروض", icon: "tag.fill", color: Color(hex: 0xB58CF0)),
    NavItem(tag: 4, title: "حسابي", icon: "person.fill", color: Color(hex: 0x6FB7F0)),
]
struct RootView: View {
    @EnvironmentObject var cart: Cart
    @EnvironmentObject var session: Session
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")
    @State private var showCart = false
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.bg.ignoresSafeArea()
            content
            overlays
            NavBar(tab: $tab)
        }
        .sheet(isPresented: $showCart) {
            CartView().environmentObject(cart).environmentObject(session).environment(\.layoutDirection, .rightToLeft)
        }
    }
    @ViewBuilder var content: some View {
        switch tab {
        case 0: HomeView(goStores: { tab = 1 }, goOffers: { tab = 3 })
        case 1: StoresListView()
        case 2: OrdersView()
        case 3: OffersView()
        default: AccountView()
        }
    }
    var overlays: some View {
        VStack {
            Spacer()
            HStack {
                Button { } label: {
                    Image(systemName: "sparkles").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                        .frame(width: 58, height: 58).background(Color.brand).clipShape(Circle())
                        .shadow(color: Color.brand.opacity(0.4), radius: 10, y: 6)
                }
                Spacer()
                if cart.count > 0 {
                    Button { showCart = true } label: {
                        ZStack(alignment: .topLeading) {
                            Image(systemName: "cart").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                                .frame(width: 54, height: 54).background(Color.brand.opacity(0.55)).clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
                            Text("\(cart.count)").font(.tj(11, true)).foregroundColor(Color(hex: 0x6E0C28))
                                .frame(width: 20, height: 20).background(Color.champagne).clipShape(Circle())
                        }
                    }.accessibilityLabel("السلة").accessibilityIdentifier("customerCart")
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 108)
        }
    }
}
struct NavBar: View {
    @Binding var tab: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(navItems, id: \.tag) { it in
                Button { tab = it.tag } label: {
                    VStack(spacing: 4) {
                        Image(systemName: it.icon).font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                            .frame(width: 34, height: 34).background(it.color.opacity(tab == it.tag ? 1 : 0.55)).clipShape(Circle())
                        Text(it.title).font(.tj(12, tab == it.tag)).foregroundColor(tab == it.tag ? .brand : .muted)
                    }.frame(maxWidth: .infinity)
                }.buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10).padding(.horizontal, 6)
        .background(Color.white).cornerRadius(30)
        .shadow(color: Color.black.opacity(0.14), radius: 16, y: 6)
        .padding(.horizontal, 14).padding(.bottom, 6)
    }
}
