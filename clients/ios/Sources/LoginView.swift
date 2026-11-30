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

                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("服务器地址")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            TextField("公网地址，如 nas.example.com:5666", text: $server)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(13)
                                .background(Theme.glassFill(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.glassStroke(scheme), lineWidth: 1))
                            Text("自动识别 http/https 与服务路径，无需手动填写内部端口或 /app/ting-reader。")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("账号与密码")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            TextField("用户名", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(13)
                                .background(Theme.glassFill(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.glassStroke(scheme), lineWidth: 1))

                            SecureField("密码", text: $password)
                                .padding(13)
                                .background(Theme.glassFill(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.glassStroke(scheme), lineWidth: 1))
                        }

                        if let e = errorText {
                            Text(e)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        Button {
                            Haptic.strong()
                            submit()
                        } label: {
                            HStack(spacing: 8) {
                                if busy {
                                    ProgressView().tint(.white)
                                    Text("正在连接…")
                                } else {
                                    Text("登录")
                                }
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(canSubmit ? Theme.accent : Theme.accent.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: canSubmit ? Theme.accent.opacity(0.35) : .clear, radius: 14, y: 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSubmit)
                        .padding(.top, 4)
                    }
                    .padding(18)
                    .glassSurface(cornerRadius: 22)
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
