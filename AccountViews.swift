import SwiftUI
struct LoginView: View {
    @EnvironmentObject var session: Session
    var title = "حسابي"
    var note = "أنت تتصفح كضيف. سجّل دخولك لمتابعة طلباتك وإدارة عناوينك."
    @State private var phone = ""
    @State private var pass = ""
    @State private var name = ""
    @State private var addr = ""
    @State private var email = ""
    @State private var err = ""
    @State private var busy = false
    @State private var form = false
    @State private var signup = false
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: title)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if !form {
                        Text(note).font(.tj(14)).foregroundColor(.muted).multilineTextAlignment(.center).padding(.top, 30)
                        Button { form = true } label: {
                            Text("دخول / تسجيل").font(.tj(17, true)).foregroundColor(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
                        }.padding(.top, 10)
                    } else {
                        if signup { field("الاسم", $name, kb: .default).padding(.top, 20) }
                        field("رقم الجوال", $phone).accessibilityIdentifier("customerPhone").padding(.top, signup ? 0 : 20)
                        field(signup ? "كلمة المرور (6 أحرف على الأقل)" : "كلمة المرور", $pass, secure: true).accessibilityIdentifier("customerPassword")
                        if signup {
                            field("العنوان", $addr, kb: .default)
                            field("البريد (اختياري)", $email, kb: .emailAddress)
                        }
                        if !err.isEmpty { Text(err).font(.tj(13)).foregroundColor(.red) }
                        Button { submit() } label: {
                            Text(busy ? "..." : (signup ? "إنشاء" : "دخول")).font(.tj(17, true)).foregroundColor(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.brand).clipShape(RoundedRectangle(cornerRadius: 18))
                        }.disabled(busy || phone.isEmpty || pass.isEmpty).accessibilityIdentifier("customerSignIn")
                        Button { signup.toggle(); err = "" } label: {
                            Text(signup ? "لديك حساب؟ تسجيل الدخول" : "ليس لديك حساب؟ إنشاء حساب جديد").font(.tj(14)).foregroundColor(.brand)
                        }
                    }
                    Spacer()
                }.padding(16)
            }
        }
        .background(Color.bg.ignoresSafeArea())
        .onAppear {
            if UserDefaults.standard.bool(forKey: "showForm") { form = true }
            if UserDefaults.standard.bool(forKey: "demoSignup") { form = true; signup = true }
        }
    }
    func submit() {
        busy = true; err = ""
        let ph = phone.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        Task {
            if signup {
                let n = name.trimmingCharacters(in: .whitespaces), a = addr.trimmingCharacters(in: .whitespaces)
                if n.isEmpty || a.isEmpty { err = "الرجاء تعبئة كل الحقول" }
                else if ph.range(of: "^\\+?\\d{8,15}$", options: .regularExpression) == nil { err = "رقم الجوال غير صحيح" }
                else if pass.count < 6 { err = "كلمة المرور 6 أحرف على الأقل" }
                else {
                    do { try await session.signup(name: n, phone: ph, password: pass, address: a, email: email.trimmingCharacters(in: .whitespaces)) }
                    catch { let m = error.localizedDescription; err = m.range(of: "phone exists", options: .caseInsensitive) != nil ? "رقم الجوال مسجّل بالفعل، سجّل دخولك" : m }
                }
            } else {
                do { try await session.login(phone: ph, password: pass) } catch { err = error.localizedDescription }
            }
            busy = false
        }
    }
    @ViewBuilder func field(_ ph: String, _ b: Binding<String>, secure: Bool = false, kb: UIKeyboardType = .phonePad) -> some View {
        Group {
            if secure { SecureField(ph, text: b) } else { TextField(ph, text: b).keyboardType(kb) }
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
