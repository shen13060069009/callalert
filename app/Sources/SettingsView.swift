import SwiftUI

struct JumpOption: Identifiable {
    let id: String
    let title: String
    let sub: String
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore

    private let jumpOptions: [JumpOption] = [
        JumpOption(id: "shortcut", title: "Moonlight（免费）", sub: "接听后运行「快捷指令」→ 自动打开 Moonlight 串流电脑"),
        JumpOption(id: "none", title: "不跳转", sub: "接听后只停在本 App"),
        JumpOption(id: "custom", title: "自定义链接", sub: "填其他 App 的 URL Scheme")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Text("设置")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 18)

                serverCard
                jumpCard
                diagCard
                footer
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 36)
        }
        .background(Color.pageBG.ignoresSafeArea())
    }

    // MARK: - 服务器

    private var connColor: Color {
        switch store.connection {
        case .online: return Color(hex: 0x14A06B)
        case .checking: return .amber
        case .offline: return .danger
        }
    }

    private var serverCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("来电服务地址")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.ink)
                Text("已部署在上海服务器，手机在任意网络都能连，不用和电脑同一 Wi‑Fi")
                    .font(.system(size: 12))
                    .foregroundColor(.subInk)
                    .padding(.bottom, 2)

                TextField("https://dongchacaijing.com/callalert-7431d894", text: $store.serverURL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .background(Color.fieldBG)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(spacing: 8) {
                    Circle().fill(connColor).frame(width: 8, height: 8)
                    Text(store.connText)
                        .font(.system(size: 12))
                        .foregroundColor(.subInk)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("保存并测试") {
                        Task { await store.saveServer() }
                    }
                    .buttonStyle(SoftButtonStyle())
                }
            }
        }
    }

    // MARK: - 接听后跳转

    private var jumpCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text("接听来电后自动打开")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.ink)
                Text("点「接听」后直接跳到远控 App，省掉一步")
                    .font(.system(size: 12))
                    .foregroundColor(.subInk)
                    .padding(.bottom, 6)

                ForEach(jumpOptions) { opt in
                    Button {
                        store.jumpTarget = opt.id
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: store.jumpTarget == opt.id ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(store.jumpTarget == opt.id ? .brand : .subInk.opacity(0.45))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(opt.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.ink)
                                Text(opt.sub)
                                    .font(.system(size: 11))
                                    .foregroundColor(.subInk)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if opt.id == "shortcut" && store.jumpTarget == "shortcut" {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("快捷指令名称（在 iPhone「快捷指令」App 里建一个同名指令：打开 App → Moonlight）")
                                .font(.system(size: 11))
                                .foregroundColor(.subInk)
                                .fixedSize(horizontal: false, vertical: true)
                            TextField("远控", text: $store.shortcutName)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .font(.system(size: 14, design: .monospaced))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color.fieldBG)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .padding(.bottom, 6)
                    }

                    if opt.id == "custom" && store.jumpTarget == "custom" {
                        TextField("例如 shortcuts://run-shortcut?name=远控", text: $store.customJumpURL)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .font(.system(size: 14, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.fieldBG)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .padding(.bottom, 6)
                    }
                }

                Rectangle().fill(Color.hairline).frame(height: 0.6).padding(.vertical, 8)

                HStack(spacing: 8) {
                    Text(store.jumpURL?.absoluteString ?? "当前不跳转")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.subInk)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button("测试跳转") {
                        store.testJump()
                    }
                    .buttonStyle(SoftButtonStyle())
                }
            }
        }
    }

    // MARK: - 诊断

    private var pushStateText: String {
        if store.voipInvalidated { return "凭证被收回" }
        if store.voipReady { return "已拿到凭证" }
        return "等待下发"
    }

    private var pushStateColor: Color {
        if store.voipInvalidated { return .danger }
        if store.voipReady { return .brandBright }
        return .amber
    }

    private var pushStateIcon: String {
        store.voipReady ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
    }

    private var diagCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("本机与推送诊断")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.ink)
                    Spacer()
                    Pill(text: pushStateText, color: pushStateColor, icon: pushStateIcon)
                }

                infoRow("VoIP Token", store.voipToken.isEmpty ? "等待系统下发…" : store.voipToken, mono: true)
                infoRow("推送权限", store.diagnostics.pushEntitlementOK
                        ? "aps-environment = \(store.diagnostics.apsEnvironment)"
                        : "缺失（重签时被剥掉了）",
                        mono: true, danger: !store.diagnostics.pushEntitlementOK)
                infoRow("描述文件", store.diagnostics.profileFound
                        ? "\(store.diagnostics.profileAppId) · 至 \(store.diagnostics.profileExpiry)"
                        : "未找到 embedded.mobileprovision",
                        mono: true, danger: !store.diagnostics.profileFound)
                infoRow("服务器注册", store.registeredOnServer ? "已注册" : "未注册", mono: false, danger: !store.registeredOnServer)
                infoRow("版本", "\(store.diagnostics.appVersion) (\(store.diagnostics.build)) · \(store.diagnostics.bundleId)", mono: true)

                HStack(spacing: 10) {
                    Button("重新注册本机") {
                        Task { await store.registerDeviceForce() }
                    }
                    .buttonStyle(SoftButtonStyle())
                    Button("复制诊断报告") {
                        store.copyDiagnostics()
                    }
                    .buttonStyle(SoftButtonStyle())
                }
                .padding(.top, 4)
            }
        }
    }

    private func infoRow(_ title: String, _ value: String, mono: Bool = false, danger: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.subInk)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(mono ? .system(size: 12, design: .monospaced) : .system(size: 12))
                .foregroundColor(danger ? .danger : .ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("客服来电 CallAlert · v\(store.diagnostics.appVersion)")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.subInk)
            Text("闲鱼 / 千牛有新消息时，像真来电一样全屏响铃")
                .font(.system(size: 11))
                .foregroundColor(.subInk.opacity(0.8))
        }
        .padding(.top, 6)
    }
}
