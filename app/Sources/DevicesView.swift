import SwiftUI

struct DevicesView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Text("设备")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 18)

                phoneCard
                channelsCard
                guideCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(Color.pageBG.ignoresSafeArea())
    }

    // MARK: - 这台 iPhone

    private var tokenText: String {
        store.voipToken.isEmpty ? "等待系统下发…" : store.voipToken
    }

    private var phoneCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.brand.opacity(0.12))
                            .frame(width: 46, height: 46)
                        Image(systemName: "iphone")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.brand)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.deviceName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.ink)
                            .lineLimit(1)
                        Text(phoneSubtitle)
                            .font(.system(size: 12))
                            .foregroundColor(.subInk)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Pill(text: store.registeredOnServer ? "在线" : "未注册",
                         color: store.registeredOnServer ? .brandBright : .amber,
                         icon: store.registeredOnServer ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                }

                Rectangle().fill(Color.hairline).frame(height: 0.6)

                HStack(spacing: 8) {
                    Text("VoIP Token")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.subInk)
                    Spacer(minLength: 4)
                    Text(tokenText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if store.registeredOnServer, let at = store.lastRegisteredAt {
                    Text("本机最近一次注册：\(clockString(at.timeIntervalSince1970))")
                        .font(.system(size: 11))
                        .foregroundColor(.subInk)
                }
            }
        }
    }

    private var phoneSubtitle: String {
        if store.registeredOnServer { return "已注册到来电服务，可以接收来电" }
        if store.voipToken.isEmpty { return "还没有拿到系统推送凭证，先看「设置 → 诊断」" }
        return "有凭证，但还没注册到服务（点设置页「重新注册本机」）"
    }

    // MARK: - 来电通道

    private var channelsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text("来电通道")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.ink)
                Text("对应 4 台安卓手机。关掉后，这台手机发来的消息不会再弹来电。")
                    .font(.system(size: 12))
                    .foregroundColor(.subInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)

                ForEach(store.channels.indices, id: \.self) { idx in
                    let ch = store.channels[idx]
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color.brand.opacity(0.10))
                                .frame(width: 36, height: 36)
                            Image(systemName: channelIcon(ch))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.brand)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ch)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.ink)
                            Text(lastText(ch))
                                .font(.system(size: 11))
                                .foregroundColor(.subInk)
                        }
                        Spacer(minLength: 4)
                        Toggle("", isOn: Binding(get: {
                            !store.disabledChannels.contains(ch)
                        }, set: { newValue in
                            Task { await store.setChannel(ch, enabled: newValue) }
                        }))
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: .brand))
                    }
                    .padding(.vertical, 7)

                    if idx < store.channels.count - 1 {
                        Rectangle().fill(Color.hairline).frame(height: 0.6).padding(.leading, 48)
                    }
                }
            }
        }
    }

    private func lastText(_ ch: String) -> String {
        if let ev = store.events.first(where: { $0.device == ch }) {
            return "最近来电 " + clockString(ev.ts)
        }
        return "还没有收到过消息"
    }

    // MARK: - 接入指引

    private var guideCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("怎么把安卓手机接进来")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.ink)
                step(1, "安卓手机装 SmsForwarder，授权「通知使用权」，并加入电池白名单")
                step(2, "转发规则选「应用通知」，包名：闲鱼 com.taobao.idlefish ／ 千牛 com.taobao.qianniu")
                step(3, "发送通道选 Webhook，POST \(store.apiBase())/notify")
                VStack(alignment: .leading, spacing: 4) {
                    Text("请求体（JSON）")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.subInk)
                    Text("{\"device\":\"闲鱼A\",\"title\":\"闲鱼A\",\"body\":\"{{通知内容}}\"}")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(.ink)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.fieldBG)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .textSelection(.enabled)
                    Text("device 填这台手机的名字（闲鱼A / 闲鱼B / 千牛A / 千牛B），来电界面的大字就是它。")
                        .font(.system(size: 11))
                        .foregroundColor(.subInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.brand)
                .frame(width: 20, height: 20)
                .background(Color.brand.opacity(0.12))
                .clipShape(Circle())
            Text(text)
                .font(.system(size: 12.5))
                .foregroundColor(.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
