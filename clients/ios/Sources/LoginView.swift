import SwiftUI

struct LoginView: View {
    @EnvironmentObject var auth: AuthStore
    @Environment(\.colorScheme) private var scheme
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
            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(LinearGradient(colors: [Theme.accent, Color(red: 0.88, green: 0.32, blue: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 84, height: 84)
                                .shadow(color: Theme.accent.opacity(0.45), radius: 22, y: 10)
                            Image(systemName: "headphones")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Text("橙子听书")
                            .font(.largeTitle.bold())
                        Text("连接你的飞牛 fnOS 有声书库")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 28)

                    VStack(alignment: .leading, spacing: DS.Space.page) {
                        VStack(alignment: .leading, spacing: DS.Space.sm) {
                            Text("服务器地址")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            DSTextField(
                                placeholder: "公网地址，如 nas.example.com:5666",
                                text: $server,
                                icon: "server.rack",
                                keyboard: .URL,
                                autocap: .never,
                                disableAutocorrection: true,
                                submit: .next
                            )
                            Text("自动识别 http/https 与服务路径，无需手动填写内部端口或 /app/ting-reader。")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        VStack(alignment: .leading, spacing: DS.Space.sm) {
                            Text("账号与密码")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            DSTextField(
                                placeholder: "用户名",
                                text: $username,
                                icon: "person",
                                autocap: .never,
                                disableAutocorrection: true,
                                submit: .next
                            )
                            DSTextField(
                                placeholder: "密码",
                                text: $password,
                                isSecure: true,
                                icon: "lock",
                                submit: .go
                            )
                        }

                        if let e = errorText {
                            Text(e)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous))
                        }

                        DSPrimaryButton(
                            title: busy ? "正在连接…" : "登录",
                            loading: busy,
                            disabled: !canSubmit
                        ) {
                            submit()
                        }
                        .padding(.top, 4)
                    }
                    .padding(18)
                    .glassSurface(cornerRadius: DS.Radius.card)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .background(PageBackdrop())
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
