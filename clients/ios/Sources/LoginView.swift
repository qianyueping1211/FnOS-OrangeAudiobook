import SwiftUI

struct LoginView: View {
    @EnvironmentObject var auth: AuthStore
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var busy = false
    @State private var errorText: String?

    private var canSubmit: Bool {
        !server.trimmingCharacters(in: .whitespaces).isEmpty && !username.isEmpty && !password.isEmpty && !busy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "headphones")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 84, height: 84)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(LinearGradient(colors: [.orange, Color(red: 1, green: 0.55, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                            )
                        Text("橙子听书")
                            .font(.title.bold())
                        Text("登录到你的服务器后开始收听")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .listRowBackground(Color.clear)
                }

                Section(header: Text("服务器"), footer: Text("填写 NAS 的公网地址（域名或 IP，有端口就带上端口）。App 会自动识别 http/https 与服务路径，无需手动写内部端口或 /app/ting-reader。")) {
                    TextField("公网地址，如 nas.example.com:5666", text: $server)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section(header: Text("账号")) {
                    TextField("用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码", text: $password)
                }

                if let e = errorText {
                    Section {
                        Text(e).foregroundColor(.red).font(.subheadline)
                    }
                }

                Section {
                    Button {
                        submit()
                    } label: {
                        HStack {
                            Spacer()
                            if busy {
                                ProgressView()
                                Text("正在连接…").padding(.leading, 6)
                            } else {
                                Text("登录").fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(!canSubmit)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if server.isEmpty { server = auth.lastInput }
                if username.isEmpty { username = auth.username }
            }
        }
    }

    private func submit() {
        errorText = nil
        busy = true
        Task {
            do {
                try await auth.login(server: server, username: username.trimmingCharacters(in: .whitespaces), password: password)
            } catch {
                errorText = error.localizedDescription
            }
            busy = false
        }
    }
}
