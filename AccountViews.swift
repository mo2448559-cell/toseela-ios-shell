import SwiftUI
struct LoginView: View {
    @EnvironmentObject var session: Session
    @State private var phone = ""
    @State private var pass = ""
    @State private var err = ""
    @State private var busy = false
    var body: some View {
        VStack(spacing: 14) {
            Spacer().frame(height: 40)
            Text("توصيله").font(.largeTitle.bold()).foregroundColor(.brand)
            Text("سجّل دخولك لمتابعة طلباتك").foregroundColor(.muted)
            TextField("رقم الجوال", text: $phone).keyboardType(.phonePad).padding(14).background(Color.white).cornerRadius(14)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
            SecureField("كلمة المرور", text: $pass).padding(14).background(Color.white).cornerRadius(14)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
            if !err.isEmpty { Text(err).font(.footnote).foregroundColor(.red) }
            Button {
                busy = true; err = ""
                Task {
                    do { try await session.login(phone: phone, password: pass) } catch { err = error.localizedDescription }
                    busy = false
                }
            } label: {
                Text(busy ? "..." : "دخول").bold().frame(maxWidth: .infinity).padding(14)
                    .background(Color.brand).foregroundColor(.white).cornerRadius(14)
            }.disabled(busy || phone.isEmpty || pass.isEmpty)
            Spacer()
        }
        .padding(24).background(Color.bg.ignoresSafeArea())
    }
}
struct OrdersView: View {
    @EnvironmentObject var session: Session
    @State private var rows: [Order] = []
    @State private var loading = true
    @State private var msg = ""
    var body: some View {
        if !session.loggedIn { LoginView() } else {
            ScrollView {
                VStack(spacing: 10) {
                    Text("طلباتي").font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                    if loading { ProgressView().padding(30) }
                    if !msg.isEmpty { Text(msg).foregroundColor(.muted) }
                    ForEach(rows) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("#\(r.id) · \(r.store_name ?? "")").bold()
                            Text((r.items ?? []).map { "\($0.n ?? "") ×\($0.q ?? 0)" }.joined(separator: "، ")).font(.footnote).foregroundColor(.muted)
                            HStack {
                                Text(statusText[r.status ?? ""] ?? (r.status ?? "")).font(.footnote.bold()).foregroundColor(.brand)
                                Spacer()
                                if let t = r.total { Text(money(t)).bold() }
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white).cornerRadius(14)
                    }
                }.padding(16)
            }
            .background(Color.bg.ignoresSafeArea())
            .task {
                do { rows = try await Api.rpc("my_orders3", ["p_token": session.token], as: [Order].self); if rows.isEmpty { msg = "لا توجد طلبات بعد" } }
                catch { msg = "تعذر تحميل الطلبات" }
                loading = false
            }
        }
    }
}
struct AccountView: View {
    @EnvironmentObject var session: Session
    var body: some View {
        if !session.loggedIn { LoginView() } else {
            VStack(spacing: 16) {
                Image(systemName: "person.crop.circle.fill").font(.system(size: 64)).foregroundColor(.brand)
                Text(session.name).font(.headline)
                Button { session.logout() } label: {
                    Text("تسجيل الخروج").bold().frame(maxWidth: .infinity).padding(14)
                        .background(Color.tint).foregroundColor(.brand).cornerRadius(14)
                }.padding(.horizontal, 24)
                Spacer()
            }.padding(.top, 60).background(Color.bg.ignoresSafeArea())
        }
    }
}
