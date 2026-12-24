import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                header
                heroCard
                if let soft = store.softJumpURL {
                    jumpBanner(soft)
                }
                testCard
                recentCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(Color.pageBG.ignoresSafeArea())
    }

    // MARK: - 顶部标题

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("客服来电")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(.ink)
            Text("闲鱼 / 千牛有新消息，这台手机会像来电一样全屏响")
                .font(.system(size: 12))
                .foregroundColor(.subInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    // MARK: - 主状态卡

    private var heroOK: Bool {
        store.voipReady && !store.voipInvalidated
    }

    private var voipChipText: String {
        if store.voipInvalidated { return "推送凭证被收回" }
        if store.voipReady { return "VoIP 已就绪" }
        return "等待系统下发"
    }

    private var voipChipIcon: String {
        heroOK ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
    }

    private var registeredCount: Int {
        store.status?.devices?.count ?? 0
    }

    private var heroTitle: String {
        switch store.connection {
        case .online: return "随时待命"
        case .checking: return "正在连接电脑…"
        case .offline: return "连不上电脑"
        }
    }

    private var heroSubtitle: String {
        switch store.connection {
        case .online:
            return "监听中 · \(store.apiBase())"
        case .checking:
            return store.apiBase()
        case .offline(let why):
            return "\(why) · 去「设置」检查地址，或确认电脑上的推送服务开着"
        }
    }

    private var heroCard: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex: 0x062F23), Color(hex: 0x0E7A52), Color(hex: 0x15A06D)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 210, height: 210)
                .offset(x: 250, y: -95)
            Circle()
                .stroke(Color.amber.opacity(0.30), lineWidth: 2)
                .frame(width: 150, height: 150)
                .offset(x: 280, y: -65)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "phone.arrow.down.left").font(.system(size: 11, weight: .bold))
                        Text("来电值守").font(.system(size: 12, weight: .semibold)).tracking(1.2)
                    }
                    .foregroundColor(.white.opacity(0.85))
                    Spacer()
                    connectionPill
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(heroTitle)
                        .font(.system(size: 27, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text(heroSubtitle)
                        .font(.system(size: 12.5))
                        .foregroundColor(.white.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 7) {
                    chip(icon: voipChipIcon, text: voipChipText, warn: !heroOK)
                    chip(icon: "desktopcomputer", text: "已注册 \(registeredCount) 台", warn: registeredCount == 0)
                    if case .online(let ms) = store.connection {
                        chip(icon: "bolt.fill", text: "\(ms) ms", warn: false)
                    }
                }
            }
            .padding(20)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color(hex: 0x0E7A52).opacity(0.26), radius: 20, x: 0, y: 12)
    }

    @ViewBuilder
    private var connectionPill: some View {
        switch store.connection {
        case .online:
            HStack(spacing: 5) {
                Circle().fill(Color(hex: 0x8CF3BE)).frame(width: 6, height: 6)
                Text("已连接").font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.white.opacity(0.16))
            .clipShape(Capsule())
        case .checking:
            HStack(spacing: 5) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(0.6)
                    .frame(width: 10, height: 10)
                Text("连接中").font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.white.opacity(0.16))
            .clipShape(Capsule())
        case .offline:
            HStack(spacing: 5) {
                Circle().fill(Color.amber).frame(width: 6, height: 6)
                Text("未连接").font(.system(size: 11, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.white.opacity(0.16))
            .clipShape(Capsule())
        }
    }

    private func chip(icon: String, text: String, warn: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold))
            Text(text).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(warn ? Color.amber.opacity(0.42) : Color.white.opacity(0.15))
        .clipShape(Capsule())
    }

    // MARK: - 接听没跳过去时的兜底条

    private func jumpBanner(_ url: URL) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.up.right.square.fill")
                .font(.system(size: 24))
                .foregroundColor(.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text("刚才接听但没跳过去")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.ink)
                Text(url.absoluteString)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.subInk)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("打开") {
                UIApplication.shared.open(url, options: [:]) { _ in }
                store.softJumpURL = nil
            }
            .buttonStyle(SoftButtonStyle())
        }
        .padding(14)
        .background(Color.cardBG)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 6)
    }

    // MARK: - 测试来电

    private var testCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("打一通测试来电")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.ink)
                    Spacer()
                    Text("手机锁屏也会响")
                        .font(.system(size: 11))
                        .foregroundColor(.subInk)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(store.channels, id: \.self) { ch in
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            Task { await store.sendTest(device: ch) }
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: channelIcon(ch))
                                    .font(.system(size: 16, weight: .semibold))
                                Text(ch)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundColor(.brand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.brand.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.busyTest != nil)
                        .opacity(store.busyTest != nil && store.busyTest != ch ? 0.45 : 1)
                    }
                }

                HStack(spacing: 7) {
                    if let busy = store.busyTest {
                        ProgressView().scaleEffect(0.65).frame(width: 14, height: 14)
                        Text("正在呼叫「\(busy)」…")
                            .font(.system(size: 12))
                            .foregroundColor(.subInk)
                    } else {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                            .foregroundColor(.subInk)
                        Text("接听后自动打开「\(store.jumpName)」去电脑上回复")
                            .font(.system(size: 12))
                            .foregroundColor(.subInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
    }

    // MARK: - 最近来电

    private var recentCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("最近来电")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.ink)
                    Spacer()
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .bold))
                            Text("刷新").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.brand)
                    }
                }

                if store.events.isEmpty {
                    emptyEvents
                } else {
                    recentList
                }
            }
        }
    }

    private var emptyEvents: some View {
        VStack(spacing: 8) {
            Image(systemName: "phone.down")
                .font(.system(size: 26, weight: .light))
                .foregroundColor(.subInk.opacity(0.55))
            Text("还没有来电记录")
                .font(.system(size: 13))
                .foregroundColor(.subInk)
            Text("上面点一台设备打测试来电试试")
                .font(.system(size: 11))
                .foregroundColor(.subInk.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
    }

    private var recentList: some View {
        let shown = Array(store.events.prefix(12))
        return VStack(spacing: 0) {
            ForEach(shown.indices, id: \.self) { idx in
                EventRow(event: shown[idx])
                if idx < shown.count - 1 {
                    Rectangle()
                        .fill(Color.hairline)
                        .frame(height: 0.6)
                        .padding(.leading, 44)
                }
            }
        }
    }
}

struct EventRow: View {
    let event: CallEvent

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(color.opacity(0.14)).frame(width: 34, height: 34)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(color)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(event.device)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.ink)
                        .lineLimit(1)
                    Text(statusText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(color)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(color.opacity(0.12))
                        .clipShape(Capsule())
                    Spacer(minLength: 4)
                    Text(clockString(event.ts))
                        .font(.system(size: 11))
                        .foregroundColor(.subInk)
                }
                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.system(size: 12.5))
                        .foregroundColor(.subInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let reason = event.reason, !reason.isEmpty, event.status == "failed" {
                    Text(reason)
                        .font(.system(size: 11))
                        .foregroundColor(.danger)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 9)
    }

    private var color: Color {
        switch event.status {
        case "answered": return .brand
        case "declined": return Color(hex: 0x8E8E93)
        case "failed": return .danger
        default: return .brandBright
        }
    }

    private var icon: String {
        switch event.status {
        case "answered": return "phone.fill"
        case "declined": return "phone.down.fill"
        case "failed": return "exclamationmark.triangle.fill"
        default: return "phone.arrow.up.right"
        }
    }

    private var statusText: String {
        switch event.status {
        case "answered": return "已接听"
        case "declined": return "已挂断"
        case "failed": return "发送失败"
        case "sent": return "已呼出"
        default: return event.status
        }
    }
}
