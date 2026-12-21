import SwiftUI
import UIKit

/// LiveContainer-inspired Warm Paper (Light) & Deep Pine (Dark) design system.
enum MiaoTheme {
    static let canvasUIColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.08, green: 0.13, blue: 0.11, alpha: 1)
            : UIColor(red: 0.98, green: 0.977, blue: 0.957, alpha: 1)
    }

    static let surfaceUIColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.125, green: 0.185, blue: 0.16, alpha: 1)
            : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1)
    }

    static let subtleSurfaceUIColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.155, green: 0.225, blue: 0.195, alpha: 1)
            : UIColor(red: 0.945, green: 0.94, blue: 0.912, alpha: 1)
    }

    static let accentUIColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.66, green: 0.86, blue: 0.75, alpha: 1)
            : UIColor(red: 0.19, green: 0.36, blue: 0.29, alpha: 1)
    }

    static let onAccentUIColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.12, blue: 0.09, alpha: 1)
            : UIColor.white
    }

    static let canvas = Color(uiColor: canvasUIColor)
    static let surface = Color(uiColor: surfaceUIColor)
    static let subtleSurface = Color(uiColor: subtleSurfaceUIColor)
    static let accent = Color(uiColor: accentUIColor)
    static let onAccent = Color(uiColor: onAccentUIColor)
    static let border = Color(uiColor: accentUIColor).opacity(0.14)
    static let bannerTint = Color(uiColor: accentUIColor).opacity(0.11)

    static let cardCornerRadius: CGFloat = 22
    static let controlCornerRadius: CGFloat = 14

    static func applyGlobalAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = canvasUIColor
        nav.shadowColor = accentUIColor.withAlphaComponent(0.10)
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = canvasUIColor
        tab.shadowColor = accentUIColor.withAlphaComponent(0.10)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        UITableView.appearance().backgroundColor = canvasUIColor
        UICollectionView.appearance().backgroundColor = canvasUIColor
    }
}

/// LiveContainer-style 22pt rounded card container.
struct MiaoCard<Content: View>: View {
    var tinted: Bool = false
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tinted ? MiaoTheme.bannerTint : MiaoTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous)
                    .stroke(MiaoTheme.border, lineWidth: 1)
            )
    }
}

/// LiveContainer-style section header label.
struct MiaoSectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Strictly single-line, vertically centered icon + text label (never wraps or misaligns icon).
struct MiaoInlineIconLabel: View {
    let title: String
    let systemImage: String
    var spacing: CGFloat = 6

    var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            Image(systemName: systemImage)
                .imageScale(.medium)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

/// Vertical action tile (centered icon above single-line label) for 3-column quick action rows.
struct MiaoActionTileLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(MiaoTheme.accent)
                .frame(height: 22)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(MiaoTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MiaoTheme.border, lineWidth: 1)
        )
    }
}

/// Primary capsule button matching LiveContainer's signature action pill.
struct MiaoPrimaryButtonStyle: ButtonStyle {
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(MiaoTheme.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .background(
                Capsule()
                    .fill(MiaoTheme.accent.opacity(isDisabled ? 0.42 : (configuration.isPressed ? 0.82 : 1.0)))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// Secondary subtle capsule button matching LiveContainer's warm palette.
struct MiaoSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font((compact ? Font.caption : Font.subheadline).weight(.semibold))
            .foregroundStyle(MiaoTheme.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, compact ? 12 : 14)
            .frame(minHeight: compact ? 34 : 44)
            .background(
                Capsule()
                    .fill(MiaoTheme.bannerTint.opacity(configuration.isPressed ? 1.5 : 1.0))
            )
            .overlay(
                Capsule()
                    .stroke(MiaoTheme.border, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// Styled input field on warm canvas.
struct MiaoTextFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(MiaoTheme.subtleSurface)
            .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MiaoTheme.controlCornerRadius, style: .continuous)
                    .stroke(MiaoTheme.border, lineWidth: 1)
            )
    }
}

extension View {
    func miaoInputField() -> some View {
        modifier(MiaoTextFieldStyle())
    }
}

/// Top navigation bar connection pill.
struct ConnectionStatusPill: View {
    @EnvironmentObject var ble: PaperangBLEManager
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 6) {
                Circle()
                    .fill(ble.isReadyToPrint ? MiaoTheme.accent : Color.orange)
                    .frame(width: 8, height: 8)
                Text(ble.isReadyToPrint ? (ble.deviceInfo.modelName ?? ble.selectedModel.rawValue) : "未连接")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let bat = ble.deviceInfo.batteryPercent, ble.isReadyToPrint {
                    Text("\(bat)%")
                        .font(.caption2.monospacedDigit().weight(.medium))
                        .foregroundStyle(MiaoTheme.accent)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(MiaoTheme.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(MiaoTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Lightweight floating top toast banner.
struct MiaoToastBanner: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(MiaoTheme.onAccent)
            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MiaoTheme.onAccent)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(MiaoTheme.accent))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
    }
}

/// Global bottom floating print progress banner.
struct PrintProgressBanner: View {
    @EnvironmentObject var ble: PaperangBLEManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "printer.fill")
                    .font(.subheadline)
                    .foregroundStyle(MiaoTheme.onAccent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(MiaoTheme.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text(ble.printStatusMessage.isEmpty ? "正在打印..." : ble.printStatusMessage)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("进度 \(Int(ble.printProgress * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") {
                    ble.cancelPrint()
                }
                .buttonStyle(MiaoSecondaryButtonStyle(compact: true))
            }
            ProgressView(value: ble.printProgress)
                .tint(MiaoTheme.accent)
        }
        .padding(14)
        .background(MiaoTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MiaoTheme.cardCornerRadius, style: .continuous)
                .stroke(MiaoTheme.accent.opacity(0.28), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.12), radius: 14, y: 5)
    }
}

/// WYSIWYG thermal paper preview card with paper length estimate & tap-to-zoom.
struct ThermalPaperPreviewCard: View {
    let image: UIImage
    let widthPixels: Int
    let heightLines: Int
    var dpi: Int = 300
    var onClear: (() -> Void)? = nil

    @State private var showFullPreview = false

    private var estimatedLengthCM: String {
        let cm = Double(heightLines) / Double(max(100, dpi)) * 2.54
        return String(format: "约 %.1f cm", cm)
    }

    var body: some View {
        MiaoCard(padding: 14) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    MiaoInlineIconLabel(title: "热敏预览", systemImage: "eye.fill", spacing: 5)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MiaoTheme.accent)

                    Spacer()

                    Text("\(estimatedLengthCM) · \(widthPixels)×\(heightLines)")
                        .font(.caption2.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(MiaoTheme.subtleSurface)
                        .clipShape(Capsule())

                    if let onClear {
                        Button(action: onClear) {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(MiaoTheme.subtleSurface))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    showFullPreview = true
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(maxHeight: 360)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.black.opacity(0.14), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showFullPreview) {
            NavigationStack {
                ScrollView {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.black.opacity(0.14), lineWidth: 1)
                        )
                        .padding(16)
                }
                .background(MiaoTheme.canvas.ignoresSafeArea())
                .navigationTitle("预览 (\(estimatedLengthCM))")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showFullPreview = false }
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }
}
