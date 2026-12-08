import SwiftUI
@main
struct ToseelaApp: App {
    @StateObject private var cart = Cart()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(cart)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}
struct RootView: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("الرئيسية", systemImage: "house.fill") }.tag(0)
            Text("المتاجر").tabItem { Label("المتاجر", systemImage: "storefront") }.tag(1)
            Text("طلباتي").tabItem { Label("طلباتي", systemImage: "receipt") }.tag(2)
            Text("حسابي").tabItem { Label("حسابي", systemImage: "person") }.tag(3)
        }
        .accentColor(.brand)
    }
}
