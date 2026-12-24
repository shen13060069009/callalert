import Foundation
import SwiftUI
import UIKit

@MainActor
final class AppStore: ObservableObject {

    static let shared = AppStore()

    // MARK: - 持久化的偏好

    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: "serverURL") }
    }
    @Published var jumpTarget: String {
        didSet { UserDefaults.standard.set(jumpTarget, forKey: "jumpTarget") }
    }
    @Published var customJumpURL: String {
        didSet { UserDefaults.standard.set(customJumpURL, forKey: "customJumpURL") }
    }

    @Published var shortcutName: String {
        didSet { UserDefaults.standard.set(shortcutName, forKey: "shortcutName") }
    }

    /// 默认服务地址：部署在上海服务器（dongchacaijing.com），手机在任意网络都能连，不再依赖电脑局域网
    static let defaultServerURL = "https://dongchacaijing.com/callalert-7431d894"
    /// 默认的 iOS 快捷指令名称：内容只有一步「打开 App → Moonlight」
    static let defaultShortcutName = "远控"

    // MARK: - 运行状态

    enum Connection: Equatable {
        case checking
        case online(latency: Int)
        case offline(String)
    }

    @Published var connection: Connection = .checking
    @Published var status: ServerStatus?
    @Published var events: [CallEvent] = []

    @Published var voipToken: String
    @Published var voipReady: Bool
    @Published var voipInvalidated: Bool = false
    @Published var registeredOnServer: Bool = false
    @Published var lastRegisteredAt: Date?

    @Published var lastNotice: String?
    @Published var noticeIsError: Bool = false
    @Published var busyTest: String?
    @Published var softJumpURL: URL?
    @Published var diagnostics: Diagnostics

    private var noticeTask: Task<Void, Never>?

    private init() {
        let d = UserDefaults.standard
        // 旧版默认填的是电脑局域网 IP（192.168.x / 172.x / 10.x），升级后统一迁到上海服务器的公网地址
        let savedServer = d.string(forKey: "serverURL") ?? ""
        let isOldLan = savedServer.isEmpty
            || savedServer.contains("192.168.")
            || savedServer.contains("172.")
            || savedServer.contains("10.")
            || savedServer.contains("127.0.0.1")
            || savedServer.contains("localhost")
        self.serverURL = isOldLan ? Self.defaultServerURL : savedServer
        // 旧版的 todesk / moonlight：Moonlight iOS 端没有 URL Scheme，点不开；统一改成「快捷指令」方式
        let savedJump = d.string(forKey: "jumpTarget") ?? "shortcut"
        self.jumpTarget = (savedJump == "todesk" || savedJump == "moonlight") ? "shortcut" : savedJump
        self.customJumpURL = d.string(forKey: "customJumpURL") ?? ""
        self.shortcutName = d.string(forKey: "shortcutName") ?? Self.defaultShortcutName
        let saved = d.string(forKey: "voipToken") ?? ""
        self.voipToken = saved
        self.voipReady = !saved.isEmpty
        self.diagnostics = Diagnostics.load()
    }

    // MARK: - 派生值

    var channels: [String] {
        if let c = status?.channels, !c.isEmpty { return c }
        return ["闲鱼A", "闲鱼B", "千牛A", "千牛B"]
    }

    var disabledChannels: [String] {
        status?.disabled ?? []
    }

    var jumpURL: URL? {
        switch jumpTarget {
        case "shortcut":
            let n = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
            var comps = URLComponents()
            comps.scheme = "shortcuts"
            comps.host = "run-shortcut"
            comps.queryItems = [URLQueryItem(name: "name", value: n.isEmpty ? Self.defaultShortcutName : n)]
            return comps.url
        case "custom":
            let s = customJumpURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : URL(string: s)
        default:
            return nil
        }
    }

    var jumpName: String {
        switch jumpTarget {
        case "shortcut": return "Moonlight"
        case "custom": return customJumpURL.isEmpty ? "自定义链接" : "自定义远控"
        default: return "不跳转"
        }
    }

    var deviceName: String {
        let n = UIDevice.current.name
        return n.isEmpty ? "iPhone" : n
    }

    var connText: String {
        switch connection {
        case .online(let ms): return "连接正常 · \(ms) ms"
        case .checking: return "正在检测…"
        case .offline(let why): return why
        }
    }

    func apiBase() -> String {
        var s = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { s = Self.defaultServerURL }
        let lower = s.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            s = "http://" + s
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    // MARK: - 网络

    private func send(_ path: String, method: String = "GET", body: [String: Any]? = nil, timeout: TimeInterval = 4) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: apiBase() + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    static func friendly(_ error: Error) -> String {
        if let u = error as? URLError {
            switch u.code {
            case .timedOut: return "连接超时"
            case .cannotConnectToHost, .cannotFindHost: return "连不上电脑（服务没开或地址不对）"
            case .networkConnectionLost: return "连接被中断（检查本地网络权限）"
            case .notConnectedToInternet: return "手机没有联网"
            default: return "连接失败（\(u.code.rawValue)）"
            }
        }
        return "连接失败"
    }

    func refresh() async {
        let started = Date()
        do {
            var path = "/status"
            if !voipToken.isEmpty { path += "?token=" + voipToken }
            let res = try await send(path, timeout: 3)
            guard res.1.statusCode == 200 else { throw URLError(.badServerResponse) }
            let decoder = JSONDecoder()
            let st = try decoder.decode(ServerStatus.self, from: res.0)
            let ms = max(1, Int(Date().timeIntervalSince(started) * 1000))
            self.status = st
            self.connection = .online(latency: ms)
            if let r = st.registered {
                self.registeredOnServer = r
            }
            if let at = st.registeredAt, at > 0 {
                self.lastRegisteredAt = Date(timeIntervalSince1970: at)
            }
            if let evRes = try? await send("/events?limit=30", timeout: 3), evRes.1.statusCode == 200,
               let ev = try? decoder.decode(EventsResponse.self, from: evRes.0) {
                self.events = ev.events ?? []
            }
        } catch {
            self.connection = .offline(Self.friendly(error))
        }
    }

    func onForeground() async {
        await refresh()
        if !voipToken.isEmpty {
            await registerDevice()
        }
    }

    // MARK: - 注册

    func handleVoipToken(_ token: String) {
        voipToken = token
        voipReady = true
        voipInvalidated = false
        Task { await registerDevice() }
    }

    func handleVoipInvalidated() {
        voipToken = ""
        voipReady = false
        voipInvalidated = true
        registeredOnServer = false
    }

    func registerDevice() async {
        guard !voipToken.isEmpty else { return }
        for attempt in 0..<3 {
            do {
                let res = try await send("/register", method: "POST", body: [
                    "token": voipToken,
                    "name": deviceName,
                    "bundleId": diagnostics.bundleId
                ], timeout: 4)
                if res.1.statusCode == 200,
                   let r = try? JSONDecoder().decode(RegisterResponse.self, from: res.0), r.ok == true {
                    registeredOnServer = true
                    lastRegisteredAt = Date()
                    return
                }
            } catch {
                // 网络不通，稍后重试
            }
            if attempt < 2 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
        registeredOnServer = false
    }

    func registerDeviceForce() async {
        guard !voipToken.isEmpty else {
            showNotice("还没有 VoIP Token：推送权限可能被签名剥掉了，看下面「推送权限」一行", error: true)
            return
        }
        await registerDevice()
        if registeredOnServer {
            showNotice("已重新注册到电脑", error: false)
        } else {
            showNotice("注册失败：连不上电脑服务 \(apiBase())", error: true)
        }
    }

    // MARK: - 来电与设备

    func sendTest(device: String) async {
        busyTest = device
        defer { busyTest = nil }
        do {
            let res = try await send("/notify", method: "POST", body: [
                "device": device,
                "title": device,
                "body": "测试来电 · 点接听看能不能跳到远控",
                "test": true
            ], timeout: 12)
            let decoded = try? JSONDecoder().decode(NotifyResponse.self, from: res.0)
            if res.1.statusCode == 200, let r = decoded, r.ok == true {
                if r.skipped == true {
                    showNotice("「\(device)」在设备页被关掉了，先打开再试", error: true)
                } else {
                    showNotice("已呼叫「\(device)」，1～2 秒后手机应该全屏响起来", error: false)
                }
            } else {
                var msg = decoded?.error ?? decoded?.message ?? "发送失败"
                if let failed = decoded?.results?.first(where: { $0.ok == false }) {
                    if let reason = failed.reason, !reason.isEmpty { msg = reason }
                }
                showNotice("发送失败：\(msg)", error: true)
            }
        } catch {
            showNotice("发送失败：\(Self.friendly(error))", error: true)
        }
    }

    func setChannel(_ name: String, enabled: Bool) async {
        var cur = disabledChannels
        if enabled {
            cur.removeAll { $0 == name }
        } else if !cur.contains(name) {
            cur.append(name)
        }
        do {
            let res = try await send("/settings", method: "POST", body: ["disabled": cur], timeout: 4)
            if res.1.statusCode == 200 {
                status?.disabled = cur
            }
        } catch {
            showNotice("保存失败：连不上电脑", error: true)
        }
    }

    func reportEvent(id: String, action: String) {
        guard !id.isEmpty else { return }
        Task {
            _ = try? await send("/event", method: "POST", body: ["id": id, "action": action], timeout: 4)
            await refresh()
        }
    }

    // MARK: - 设置

    func saveServer() async {
        let normalized = apiBase()
        serverURL = normalized
        connection = .checking
        await refresh()
        if case .online = connection {
            await registerDevice()
            showNotice("已连接电脑服务：\(normalized)", error: false)
        } else {
            showNotice("地址已保存，但还连不上 \(normalized)", error: true)
        }
    }

    func testJump() {
        guard let url = jumpURL else {
            showNotice("当前设置为不跳转", error: false)
            return
        }
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok {
                Task { @MainActor in
                    AppStore.shared.showNotice("打不开 \(url.absoluteString)，确认手机上装了对应 App", error: true)
                }
            }
        }
    }

    // MARK: - 提示条

    func showNotice(_ text: String, error: Bool) {
        lastNotice = text
        noticeIsError = error
        noticeTask?.cancel()
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            if self?.lastNotice == text {
                self?.lastNotice = nil
            }
        }
    }

    // MARK: - 诊断

    func copyDiagnostics() {
        var lines: [String] = []
        lines.append("【客服来电 诊断报告】")
        lines.append("时间: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("App: \(diagnostics.appVersion) (\(diagnostics.build))  \(diagnostics.bundleId)")
        lines.append("设备: \(deviceName)  \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
        lines.append("服务器: \(apiBase())  状态: \(connText)")
        lines.append("VoIP Token: \(voipToken.isEmpty ? "(空)" : voipToken)")
        lines.append("VoIP 状态: \(voipReady ? "已就绪" : (voipInvalidated ? "被系统收回" : "等待下发"))")
        lines.append("已注册到电脑: \(registeredOnServer ? "是" : "否")")
        lines.append("推送权限: \(diagnostics.apsEnvironment)")
        if diagnostics.profileFound {
            lines.append("描述文件: \(diagnostics.profileAppId) / 团队 \(diagnostics.profileTeam) / 到期 \(diagnostics.profileExpiry)")
        } else {
            lines.append("描述文件: 未找到 embedded.mobileprovision")
        }
        lines.append("电脑端已注册设备数: \(status?.devices?.count ?? 0)")
        UIPasteboard.general.string = lines.joined(separator: "\n")
        showNotice("诊断报告已复制，直接粘贴发给电脑那边", error: false)
    }
}
