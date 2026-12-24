import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    static let brandDeep = Color(hex: 0x06382A)
    static let brand = Color(hex: 0x0E7A52)
    static let brandBright = Color(hex: 0x14A06B)
    static let amber = Color(hex: 0xF5A623)
    static let danger = Color(hex: 0xE5484D)

    static let pageBG = Color(UIColor.systemGroupedBackground)
    static let cardBG = Color(UIColor.secondarySystemGroupedBackground)
    static let fieldBG = Color(UIColor.tertiarySystemGroupedBackground)
    static let ink = Color(UIColor.label)
    static let subInk = Color(UIColor.secondaryLabel)
    static let hairline = Color(UIColor.separator).opacity(0.45)
}

struct Card<Content: View>: View {
    var padding: CGFloat
    let content: () -> Content

    init(padding: CGFloat = 18, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBG)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.05), radius: 14, x: 0, y: 8)
    }
}

struct Pill: View {
    let text: String
    var color: Color = .brand
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon = icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.13))
        .clipShape(Capsule())
    }
}

struct NoticeBar: View {
    let text: String
    let isError: Bool
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).opacity(0.75)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background((isError ? Color.danger : Color.brand).opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
    }
}

struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.brand)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color.brand.opacity(configuration.isPressed ? 0.22 : 0.12))
            .clipShape(Capsule())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = .brand

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color.opacity(configuration.isPressed ? 0.82 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

func clockString(_ ts: Double) -> String {
    let date = Date(timeIntervalSince1970: ts)
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    if Calendar.current.isDateInToday(date) {
        f.dateFormat = "HH:mm"
    } else {
        f.dateFormat = "M月d日 HH:mm"
    }
    return f.string(from: date)
}

func channelIcon(_ ch: String) -> String {
    if ch.contains("闲鱼") { return "fish.fill" }
    if ch.contains("千牛") { return "shippingbox.fill" }
    return "bell.fill"
}
