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
struct RootView: View {
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")
    var body: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("الرئيسية", systemImage: "house.fill") }.tag(0)
            Text("المتاجر").tabItem { Label("المتاجر", systemImage: "storefront") }.tag(1)
            OrdersView().tabItem { Label("طلباتي", systemImage: "receipt") }.tag(2)
            AccountView().tabItem { Label("حسابي", systemImage: "person") }.tag(3)
        }
        .accentColor(.brand)
    }
}
