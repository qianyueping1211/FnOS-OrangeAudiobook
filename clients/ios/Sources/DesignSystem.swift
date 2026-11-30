import SwiftUI

// MARK: - 橙子听书 · 统一设计系统常量（与 docs/design-system.md 一一对应）

enum DS {
    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let page: CGFloat = 16
        static let playerPage: CGFloat = 24
        static let grid: CGFloat = 14
        static let section: CGFloat = 24
    }

    enum Radius {
        static let coverSm: CGFloat = 8      // 40~56pt 封面
        static let coverMd: CGFloat = 12     // 110~160pt 网格封面
        static let coverLg: CGFloat = 16     // 172~184pt 详情大封面
        static let coverXl: CGFloat = 20     // 300pt 播放页封面
        static let input: CGFloat = 12       // 输入框 / 搜索框
        static let button: CGFloat = 14      // 主 / 次按钮
        static let card: CGFloat = 16        // 分组容器卡片
        static let floating: CGFloat = 18    // 悬浮迷你条 / 工具坞
    }

    enum Height {
        static let touchMin: CGFloat = 44    // Apple HIG 最小点击热区
        static let input: CGFloat = 48       // 标准文本输入框
        static let search: CGFloat = 40      // 内嵌搜索框
        static let button: CGFloat = 48      // 主 / 次按钮
        static let compactButton: CGFloat = 32
        static let chip: CGFloat = 32        // 可点击筛选胶囊
        static let tag: CGFloat = 22         // 只读信息标签
        static let segmented: CGFloat = 36   // 胶囊分段器
    }
}

// MARK: - 统一文本输入框（48pt 高 · 12pt 圆角 · 16pt 字体）

struct DSTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var icon: String? = nil
    var keyboard: UIKeyboardType = .default
    var autocap: TextInputAutocapitalization = .sentences
    var disableAutocorrection: Bool = false
    var submit: SubmitLabel = .done

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: DS.Space.sm) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(width: 18)
            }
            if isSecure {
                SecureField(placeholder, text: $text)
                    .font(.body)
                    .submitLabel(submit)
            } else {
                TextField(placeholder, text: $text)
                    .font(.body)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(autocap)
                    .autocorrectionDisabled(disableAutocorrection)
                    .submitLabel(submit)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: DS.Height.input)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous)
                .fill(Theme.glassFill(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous)
                .stroke(Theme.glassStroke(scheme), lineWidth: 0.75)
        )
    }
}

// MARK: - 统一内嵌搜索框（40pt 高 · 12pt 圆角 · 15pt 字体）

struct DSSearchField: View {
    let placeholder: String
    @Binding var text: String

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: DS.Space.sm) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundColor(.secondary)
            TextField(placeholder, text: $text)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: DS.Height.search)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous)
                .fill(Theme.glassFill(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.input, style: .continuous)
                .stroke(Theme.glassStroke(scheme), lineWidth: 0.75)
        )
    }
}

// MARK: - 统一可点击筛选胶囊（32pt 高 · Capsule）

struct DSChip: View {
    let title: String
    var active: Bool = false
    var showChevron: Bool = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .lineLimit(1)
            if showChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
        }
        .font(.system(size: 13, weight: active ? .semibold : .medium))
        .foregroundColor(active ? .white : .secondary)
        .padding(.horizontal, 14)
        .frame(height: DS.Height.chip)
        .background(Capsule().fill(Theme.chipFill(scheme, active: active)))
        .overlay(Capsule().stroke(active ? Color.clear : Theme.glassStroke(scheme), lineWidth: 0.75))
    }
}

// MARK: - 统一只读信息标签（22pt 高 · Capsule · 不可点击）

struct DSTag: View {
    let title: String
    var tint: Color = Theme.accent

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundColor(tint)
            .padding(.horizontal, 8)
            .frame(height: DS.Height.tag)
            .background(Capsule().fill(tint.opacity(0.15)))
    }
}

// MARK: - 统一主 / 次操作按钮（48pt 等高 · 14pt 圆角）

struct DSPrimaryButton: View {
    let title: String
    var icon: String? = nil
    var loading: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptic.strong()
            action()
        } label: {
            HStack(spacing: 7) {
                if loading {
                    ProgressView().tint(.white)
                } else if let icon = icon {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: DS.Height.button)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.button, style: .continuous)
                    .fill(disabled ? Theme.accent.opacity(0.45) : Theme.accent)
            )
            .shadow(color: disabled ? .clear : Theme.accent.opacity(0.28), radius: 12, y: 5)
        }
        .buttonStyle(.plain)
        .disabled(disabled || loading)
    }
}

struct DSSecondaryButton: View {
    let title: String
    var icon: String? = nil
    var fullWidth: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.medium))
                }
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(.primary)
            .padding(.horizontal, fullWidth ? 0 : 18)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: DS.Height.button)
            .glassSurface(cornerRadius: DS.Radius.button)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 统一区块标题栏

struct DSSectionHeader<Trailing: View>: View {
    let title: String
    var count: Int? = nil
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.colorScheme) private var scheme

    init(_ title: String, count: Int? = nil, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.count = count
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.title3.bold())
                .foregroundColor(.primary)
            if let c = count, c > 0 {
                Text("\(c)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Theme.glassFill(scheme), in: Capsule())
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, DS.Space.page)
    }
}
