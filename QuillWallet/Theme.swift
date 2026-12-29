import SwiftUI
import Combine

// 1. 主题模式枚举
enum AppThemeMode: String, CaseIterable {
    case system // 跟随系统
    case light  // 纯白画布
    case dark   // 深色主题
    case accent // 蔚蓝
}

// 2. 轻量 Hex 扩展
extension Color {
    init(hex: String, alpha: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        self.init(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255.0,
            green: Double((rgb >> 8) & 0xFF) / 255.0,
            blue: Double(rgb & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

// 3. 响应式主题管理器（单 @Published 极简高性能架构，对齐 I18n.shared）
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    // 仅保留 1 个 @Published，先赋值所有普通颜色字段，最后触发一次精准重绘
    @Published private(set) var currentMode: AppThemeMode = .system

    // 语义化颜色成员字段（零 Combine 包装器开销）
    var bgCanvas: Color = .clear
    var bgSurface: Color = .clear
    var bgElevated: Color = .clear
    var bgHover: Color = .clear
    var textPrimary: Color = .clear
    var textSecondary: Color = .clear
    var primaryBtnBg: Color = .clear
    var primaryBtnText: Color = .clear
    var brandAccent: Color = .clear
    var borderSubtle: Color = .clear
    var divider: Color = .clear
    var popoverBorder: Color = .clear
    var popoverShadow: Color = .clear

    /// 当前实际生效的是否为深色（供按钮悬停、阴影等细节判断）
    var isDark: Bool = false

    /// 供根视图绑定 .preferredColorScheme(theme.preferredColorScheme) 同步原生弹窗/红绿灯外观
    var preferredColorScheme: ColorScheme? {
        switch currentMode {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        case .accent: return .light
        }
    }

    private var appearanceObservation: NSKeyValueObservation?

    private init() {
        let savedMode: AppThemeMode
        if let saved = UserDefaults.standard.string(forKey: "app_theme_mode"),
           let mode = AppThemeMode(rawValue: saved) {
            savedMode = mode
        } else {
            savedMode = .accent
        }

        // 监听 macOS 系统深浅色切换
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, self.currentMode == .system else { return }
                self.applySystemAppearance()
                self.objectWillChange.send()
            }
        }

        switchTheme(savedMode)
    }

    // - 统一切换入口
    func switchTheme(_ mode: AppThemeMode) {
        switch mode {
        case .accent:
            NSApp.appearance = NSAppearance(named: .aqua)
            applyAccent()
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
            applyWhite()
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
            applyDark()
        case .system:
            NSApp.appearance = nil // 交还给 macOS 系统自动控制
            applySystemAppearance()
        }

        currentMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "app_theme_mode")
        
        // 强制刷新所有已打开窗口的外框与阴影，消除残留黑边
        for window in NSApp.windows {
            window.invalidateShadow()
            window.contentView?.needsDisplay = true
        }
    }

    private func applySystemAppearance() {
        let systemDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        systemDark ? applyDark() : applyWhite()
    }

    // - 浅色+蔚蓝主题色板
    func applyAccent() {
        isDark         = false
        bgCanvas       = Color(hex: "#F6F7F9")
        bgSurface      = Color(hex: "#FFFFFF")
        bgElevated     = Color(hex: "#F1F3F6")
        bgHover        = Color(hex: "#000000", alpha: 0.04)
        textPrimary    = Color(hex: "#1D1D1F")
        textSecondary  = Color(hex: "#6E6E73")
        primaryBtnBg   = Color(hex: "#1677FF")
        primaryBtnText = Color(hex: "#FFFFFF")
        brandAccent    = Color(hex: "#1677FF")
        borderSubtle   = Color(hex: "#000000", alpha: 0.07)
        divider        = Color(hex: "#000000", alpha: 0.06)
        popoverBorder  = .clear
        popoverShadow  = Color(hex: "#000000", alpha: 0.14)
    }
    
    // - 纯白主题
    func applyWhite() {
        isDark         = false
        bgCanvas       = Color(hex: "#FFFFFF") // 纯白窗口画布，小窗更通透突出
        bgSurface      = Color(hex: "#F6F7F9") // 极浅冷灰卡片表面，与纯白底拉开柔和层次
        bgElevated     = Color(hex: "#ECEFF3") // 胶囊按钮 / 搜索槽 / 地址条（略深一阶，无边框也清晰）
        bgHover        = Color(hex: "#000000", alpha: 0.045) // 悬停微暗反馈
        textPrimary    = Color(hex: "#141518") // 深炭黑主文字，在纯白底上对比度极高
        textSecondary  = Color(hex: "#6B7280") // 中性冷灰次要文字
        primaryBtnBg   = Color(hex: "#141518") // 深炭黑主按钮
        primaryBtnText = Color(hex: "#FFFFFF")
        brandAccent    = Color(hex: "#4B5563")
        borderSubtle   = Color(hex: "#000000", alpha: 0.06) // 极淡冷灰描边，锁住浅灰卡片边缘
        divider        = Color(hex: "#000000", alpha: 0.06)
        popoverBorder  = .clear                // 弹窗保持无描边，避免投影发糊
        popoverShadow  = Color(hex: "#000000", alpha: 0.16)
    }

    // - 深色主题色板
    func applyDark() {
        isDark         = true
        bgCanvas       = Color(hex: "#111215")
        bgSurface      = Color(hex: "#1A1C21")
        bgElevated     = Color(hex: "#24272E")
        bgHover        = Color(hex: "#FFFFFF", alpha: 0.05)
        textPrimary    = Color(hex: "#F2F4F8")
        textSecondary  = Color(hex: "#9499A6")
        primaryBtnBg   = Color(hex: "#F2F4F8")
        primaryBtnText = Color(hex: "#111215")
        brandAccent    = Color(hex: "#A1A7B5")
        borderSubtle   = Color(hex: "#FFFFFF", alpha: 0.08)
        divider        = Color(hex: "#FFFFFF", alpha: 0.06)
        popoverBorder  = Color(hex: "#FFFFFF", alpha: 0.12)
        popoverShadow  = Color(hex: "#000000", alpha: 0.45)
    }
}

// 4. 通用自适应卡片容器
struct AdaptiveCard<Content: View>: View {
    @ObservedObject private var theme = ThemeManager.shared
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(theme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
            )
            .shadow(
                color: theme.isDark ? .clear : Color.black.opacity(0.03),
                radius: 6, x: 0, y: 2
            )
    }
}

// 5. 主操作按钮样式（替代系统 .borderedProminent，纯平高质感）
struct PrimaryButtonStyle: ButtonStyle {
    @ObservedObject private var theme = ThemeManager.shared
    var cornerRadius: CGFloat = 10
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(theme.primaryBtnText)
            .background(theme.primaryBtnBg)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : (isHovered ? 0.92 : 1.0))
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

// 6. 次级按钮 / 胶囊按钮样式（替代系统 .bordered，带微光描边与悬停反馈）
struct SecondaryPillButtonStyle: ButtonStyle {
    @ObservedObject private var theme = ThemeManager.shared
    var cornerRadius: CGFloat = 12
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(theme.textPrimary)
            .background(
                theme.bgElevated
                    .overlay(
                        theme.isDark
                            ? Color.white.opacity(isHovered ? 0.06 : 0.0)
                            : Color.black.opacity(isHovered ? 0.04 : 0.0)
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        theme.isDark
                            ? Color.white.opacity(isHovered ? 0.16 : 0.09)
                            : Color.black.opacity(isHovered ? 0.14 : 0.07),
                        lineWidth: 1
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

// 7. 图标按钮悬停底色修饰符（用于右上角设置、刷新图标）
struct IconHoverButtonStyle: ButtonStyle {
    @ObservedObject private var theme = ThemeManager.shared
    @State private var isHovered = false
    var padding: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(padding)
            .padding(.horizontal, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        theme.isDark
                            ? Color.white.opacity(isHovered ? 0.08 : 0.0)
                            : Color.black.opacity(isHovered ? 0.05 : 0.0)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

// 8. 自定义高对比分段选择器（替代原生 .segmented Picker，彻底解决深色下黑字无边框问题）
struct ThemedSegmentedPicker<SelectionValue: Hashable>: View {
    @ObservedObject private var theme = ThemeManager.shared
    let options: [(title: String, value: SelectionValue)]
    @Binding var selection: SelectionValue

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.value) { item in
                let isSelected = selection == item.value
                Button(action: {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = item.value
                    }
                }) {
                    Text(item.title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? theme.primaryBtnText : theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? theme.primaryBtnBg : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(theme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: 1)
        )
    }
}

// 9. 自定义主题密码输入框（替代原生 .roundedBorder，消除深色默认边框与发灰底色）
struct ThemedSecureField: View {
    @ObservedObject private var theme = ThemeManager.shared
    let placeholder: String
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        SecureField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
            )
            .onSubmit {
                onSubmit?()
            }
    }
}

// 10. 自定义主题搜索框（替代原生半透明搜索栏，适用于弹窗与列表过滤）
struct ThemedSearchField: View {
    @ObservedObject private var theme = ThemeManager.shared
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption2)
                .foregroundStyle(theme.textSecondary)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.caption)
                .foregroundStyle(theme.textPrimary)

            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(theme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// 13. 自定义主题文本输入框（替代原生 .roundedBorder，支持自定义字体与内边距）
struct ThemedTextField: View {
    @ObservedObject private var theme = ThemeManager.shared
    let placeholder: String
    @Binding var text: String
    var font: Font = .system(size: 13)
    var useCanvasBackground: Bool = false
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(font)
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(useCanvasBackground ? theme.bgCanvas : theme.bgElevated)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
            )
            .onSubmit {
                onSubmit?()
            }
    }
}

// - 14. 自定义主题下拉选择器（替代原生 .menu Picker，外观完全跟随 ThemeManager）
struct ThemedMenuPicker<SelectionValue: Hashable, Content: View>: View {
    @ObservedObject private var theme = ThemeManager.shared
    let title: String
    @Binding var selection: SelectionValue
    @ViewBuilder let content: () -> Content
    @State private var isHovered = false

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? theme.bgHover : theme.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .onHover { isHovered = $0 }
    }
}

// - 15. 自定义主题加载指示器（替代原生 ProgressView，彻底解决深色模式下菊花看不清问题）
struct ThemedProgressView: View {
    @ObservedObject private var theme = ThemeManager.shared
    var size: CGFloat = 14
    var color: Color? = nil

    @State private var isAnimating = false
    private let spokeCount = 6

    var body: some View {
        let activeColor = color ?? theme.textSecondary
        ZStack {
            ForEach(0..<spokeCount, id: \.self) { index in
                Capsule()
                    .fill(activeColor)
                    .frame(width: size * 0.13, height: size * 0.28)
                    .offset(y: -size * 0.34)
                    .rotationEffect(.degrees(Double(index) * (360.0 / Double(spokeCount))))
                    .opacity(1.0 - (Double(index) / Double(spokeCount)) * 0.75)
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(isAnimating ? 360 : 0))
        .animation(.linear(duration: 0.85).repeatForever(autoreverses: false), value: isAnimating)
        .onAppear {
            isAnimating = true
        }
    }
}

// 16. 统一交互式列表行卡片（适用于账户管理、地址簿、已连接网站、网络列表）
struct InteractiveListCard<Content: View>: View {
    @ObservedObject private var theme = ThemeManager.shared
    var isSelected: Bool = false
    var accentColor: Color? = nil
    var padding: CGFloat = 11
    var cornerRadius: CGFloat = 10
    var onTap: (() -> Void)? = nil
    @ViewBuilder let content: (_ isHovered: Bool) -> Content

    @State private var isHovered = false

    var body: some View {
        let activeColor = accentColor ?? theme.brandAccent
        let borderColor: Color = {
            if isSelected { return activeColor.opacity(0.6) }
            if isHovered  { return theme.popoverBorder }
            return theme.borderSubtle
        }()

        HStack(spacing: 10) {
            content(isHovered)
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(theme.bgSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(isHovered ? theme.bgHover : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1)
        )
        .shadow(
            color: theme.isDark ? .clear : Color.black.opacity(0.03),
            radius: 5, x: 0, y: 2
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { isHovered = $0 }
    }
}


// 11. 通用可选列表行背景修饰符（统一悬停与选中态）
struct SelectableRowModifier: ViewModifier {
    @ObservedObject private var theme = ThemeManager.shared
    let isSelected: Bool
    let isHovered: Bool
    var cornerRadius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(isSelected ? theme.bgElevated : (isHovered ? theme.bgHover : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(isSelected ? theme.borderSubtle : .clear, lineWidth: 1)
            )
    }
}

extension View {
    func selectableRowStyle(isSelected: Bool, isHovered: Bool, cornerRadius: CGFloat = 8) -> some View {
        modifier(SelectableRowModifier(isSelected: isSelected, isHovered: isHovered, cornerRadius: cornerRadius))
    }
}

// 12. 通用悬浮弹窗卡片修饰符（统一浮层背景、微光描边与立体投影）
struct PopoverCardModifier: ViewModifier {
    @ObservedObject private var theme = ThemeManager.shared
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background(theme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(theme.popoverBorder, lineWidth: 1)
            )
            .shadow(color: theme.popoverShadow, radius: 14, x: 0, y: 6)
    }
}

extension View {
    func popoverCardStyle(cornerRadius: CGFloat = 12) -> some View {
        modifier(PopoverCardModifier(cornerRadius: cornerRadius))
    }
}
