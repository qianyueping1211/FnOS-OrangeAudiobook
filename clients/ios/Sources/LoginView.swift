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
                        Image("BrandLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .shadow(color: Theme.accent.opacity(0.45), radius: 22, y: 10)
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
