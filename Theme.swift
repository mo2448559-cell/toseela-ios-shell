import SwiftUI
extension Color {
    init(hex: UInt32) { self.init(red: Double((hex>>16)&255)/255, green: Double((hex>>8)&255)/255, blue: Double(hex&255)/255) }
    static let brand = Color(hex: 0x9F1239)
    static let brandL = Color(hex: 0xB3204A)
    static let brandD = Color(hex: 0x6E0C28)
    static let champagne = Color(hex: 0xE7C77E)
    static let tint = Color(hex: 0xFCE7EC)
    static let bg = Color(hex: 0xF7F3F4)
    static let muted = Color(hex: 0x7A6C71)
    static let line = Color(hex: 0xEADDE1)
    static let ink = Color(hex: 0x1D1216)
}
extension Font {
    static func tj(_ s: CGFloat, _ bold: Bool = false) -> Font { .custom(bold ? "Tajawal-Bold" : "Tajawal-Regular", size: s) }
}
struct RoundedCorner: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: r, height: r)).cgPath)
    }
}
struct GradBG: View {
    var body: some View {
        LinearGradient(colors: [.brandL, .brandD], startPoint: .topLeading, endPoint: .bottomTrailing)
            .clipShape(RoundedCorner(r: 28)).ignoresSafeArea(edges: .top)
    }
}
struct PageHeader: View {
    let title: String
    var onBack: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            if let b = onBack {
                Button(action: b) {
                    Image(systemName: "arrow.right").font(.system(size: 16, weight: .bold)).foregroundColor(.white)
                        .frame(width: 40, height: 40).background(Color.white.opacity(0.16)).cornerRadius(12)
                }
            }
            Text(title).font(.tj(20, true)).foregroundColor(.white)
            Spacer()
        }
        .padding(.horizontal, 16).padding(.top, 58).padding(.bottom, 16)
        .background(GradBG())
    }
}
struct Img: View {
    let src: String?
    var body: some View {
        if let u = dataImage(src) { Image(uiImage: u).resizable().scaledToFill() }
        else if let s = src, s.hasPrefix("http"), let url = URL(string: s) {
            AsyncImage(url: url) { ph in
                if let i = ph.image { i.resizable().scaledToFill() } else { Color.tint }
            }
        } else { Color.tint }
    }
}
func catAsset(_ c: String) -> String {
    func has(_ p: [String]) -> Bool { p.contains { c.contains($0) } }
    if has(["مطعم", "مطاعم", "برجر", "شاورما", "وجبات"]) { return "cat_restaurant" }
    if has(["حلو", "كيك"]) { return "cat_dessert" }
    if has(["مقه", "مقا", "قهو", "كافيه"]) { return "cat_coffee" }
    if has(["صيدل", "دواء", "أدوية"]) { return "cat_pharmacy" }
    if has(["جمال", "عناية", "تجميل"]) { return "cat_beauty" }
    if has(["خضار", "خضر", "فواك"]) { return "cat_veg" }
    if has(["لحوم", "لحم", "دواجن", "دجاج"]) { return "cat_meat" }
    if has(["مخبوز", "خبز"]) { return "cat_bakery" }
    if has(["مشروب", "عصير"]) { return "cat_drinks" }
    if has(["ألبان", "البان", "لبن", "جبن", "بيض"]) { return "cat_dairy" }
    if has(["منزل", "تنظيف"]) { return "cat_home" }
    return "cat_grocery"
}
func catURL(_ c: String) -> String { "https://mo2448559-cell.github.io/jibli/app/assets/" + catAsset(c) + ".jpg" }
