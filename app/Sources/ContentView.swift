import SwiftUI
import UIKit

struct ContentView: View {

    @AppStorage("serverURL") private var serverURL: String = "http://192.168.1.21:8686"
    @State private var token: String = UserDefaults.standard.string(forKey: "voipToken") ?? ""
    @State private var message: String = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("推送服务器地址")) {
                    TextField("http://192.168.1.21:8686", text: $serverURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    Button("保存并重新注册") {
                        UserDefaults.standard.set(serverURL, forKey: "serverURL")
                        PushManager.shared.register(token: token.isEmpty
                                                    ? (UserDefaults.standard.string(forKey: "voipToken") ?? "")
                                                    : token)
                        message = "已提交，电脑端应能看到 token"
                    }
                }

                Section(header: Text("本机 VoIP Token")) {
                    if token.isEmpty {
                        Text("等待系统下发…先确认已允许通知并联网")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    } else {
                        Text(token)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }

                Section(header: Text("测试")) {
                    Button("让电脑给我打一通测试来电") {
                        sendTest()
                    }
                    if !message.isEmpty {
                        Text(message).font(.footnote).foregroundColor(.secondary)
                    }
                }

                Section(footer: Text("来电界面由系统渲染：锁屏也会全屏弹出，可接听或挂断。接听后 3 秒自动结束（它只是提醒，不是真通话）。App 需要至少启动过一次，VoIP 推送才能在后台唤醒它。")) {
                    EmptyView()
                }
            }
            .navigationTitle("客服来电")
        }
        .onAppear {
            token = UserDefaults.standard.string(forKey: "voipToken") ?? ""
            if !token.isEmpty {
                PushManager.shared.register(token: token)
            }
        }
    }

    private func sendTest() {
        let base = serverURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: base + "/notify") else {
            message = "地址格式不对"
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "title": "闲鱼A：测试来电",
            "body": "这是一条来自电脑的测试提醒"
        ])
        URLSession.shared.dataTask(with: req) { _, resp, err in
            DispatchQueue.main.async {
                if let err = err {
                    message = "发送失败：\(err.localizedDescription)"
                } else if let http = resp as? HTTPURLResponse {
                    message = "电脑已接收（HTTP \(http.statusCode)），1～2 秒后应弹出"
                } else {
                    message = "已发送"
                }
            }
        }.resume()
    }
}
