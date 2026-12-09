import SwiftUI
struct LoginView: View {
    @EnvironmentObject var session: Session
    var title = "حسابي"
    var note = "أنت تتصفح كضيف. سجّل دخولك لمتابعة طلباتك وإدارة عناوينك."
    @State private var phone = ""
    @State private var pass = ""
    @State private var err = ""
    @State private var busy = false
    @State private var form = false
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: title)
            VStack(spacing: 14) {
                if !form {
                    Text(note).font(.tj(14)).foregroundColor(.muted).multilineTextAlignment(.center).padding(.top, 30)
                    Button { form = true } label: {
                        Text("دخول / تسجيل").font(.tj(17, true)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
                    }.padding(.top, 10)
                } else {
                    field("رقم الجوال", $phone, secure: false).padding(.top, 20)
                    field("كلمة المرور", $pass, secure: true)
                    if !err.isEmpty { Text(err).font(.tj(13)).foregroundColor(.red) }
                    Button {
                        busy = true; err = ""
                        Task {
                            do { try await session.login(phone: phone, password: pass) } catch { err = error.localizedDescription }
                            busy = false
                        }
                    } label: {
                        Text(busy ? "..." : "دخول").font(.tj(17, true)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
                    }.disabled(busy || phone.isEmpty || pass.isEmpty)
                }
                Spacer()
            }.padding(16)
        }
        .background(Color.bg.ignoresSafeArea())
        .onAppear { if UserDefaults.standard.bool(forKey: "showForm") { form = true } }
    }
    @ViewBuilder func field(_ ph: String, _ b: Binding<String>, secure: Bool) -> some View {
        Group {
            if secure { SecureField(ph, text: b) } else { TextField(ph, text: b).keyboardType(.phonePad) }
        }
        .font(.tj(16)).padding(16).background(Color.white).cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.line))
    }
}
struct OrdersView: View {
    @EnvironmentObject var session: Session
    @State private var rows: [Order] = []
    @State private var loading = true
    @State private var msg = ""
    var body: some View {
        if UserDefaults.standard.bool(forKey: "demoTrack") { TrackView(id: 1234, store: "أسواق الندى") }
        else if !session.loggedIn { LoginView(title: "طلباتي", note: "سجّل دخولك لمتابعة طلباتك.") } else {
            NavigationStack { ordersBody }
        }
    }
    var ordersBody: some View {
        Group {
            VStack(spacing: 0) {
                PageHeader(title: "طلباتي")
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        if loading { ProgressView().padding(30) }
                        if !msg.isEmpty { Text(msg).font(.tj(14)).foregroundColor(.muted).padding(30) }
                        ForEach(rows) { r in
                            NavigationLink(destination: TrackView(id: r.id, store: r.store_name ?? "")) { orderCard(r) }.buttonStyle(.plain)
                        }
                        Color.clear.frame(height: 120)
                    }.padding(16)
                }
            }
            .background(Color.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .task {
                do { rows = try await Api.rpc("my_orders3", ["p_token": session.token], as: [Order].self); if rows.isEmpty { msg = "لا توجد طلبات بعد" } }
                catch { msg = "تعذر تحميل الطلبات" }
                loading = false
            }
        }
    }
    func orderCard(_ r: Order) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("#\(r.id) · \(r.store_name ?? "")").font(.tj(16, true)).foregroundColor(.ink)
            Text((r.items ?? []).map { "\($0.n ?? "") ×\($0.q ?? 0)" }.joined(separator: "، ")).font(.tj(13)).foregroundColor(.muted)
            HStack {
                Text(statusText[r.status ?? ""] ?? (r.status ?? "")).font(.tj(13, true)).foregroundColor(.brand)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Color.tint).clipShape(Capsule())
                Spacer()
                if let t = r.total { Text(money(t)).font(.tj(15, true)).foregroundColor(.ink) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
struct AccountView: View {
    @EnvironmentObject var session: Session
    var body: some View {
        if !session.loggedIn { LoginView() } else {
            VStack(spacing: 0) {
                PageHeader(title: "حسابي")
                VStack(spacing: 16) {
                    Text(session.name).font(.tj(18, true)).foregroundColor(.ink).padding(.top, 30)
                    Button { session.logout() } label: {
                        Text("تسجيل الخروج").font(.tj(16, true)).foregroundColor(.brand)
                            .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.tint).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    Spacer()
                }.padding(16)
            }
            .background(Color.bg.ignoresSafeArea())
        }
    }
}
