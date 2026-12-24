import Foundation
import PushKit
import UIKit

/// 负责接收 VoIP 推送，并把它变成系统级的来电界面
final class PushManager: NSObject, PKPushRegistryDelegate {

    static let shared = PushManager()
    private var registry: PKPushRegistry?

    func start() {
        let r = PKPushRegistry(queue: .main)
        r.delegate = self
        r.desiredPushTypes = [.voIP]
        registry = r
    }

    // MARK: - 拿到 token
    func pushRegistry(_ registry: PKPushRegistry,
                      didUpdate credentials: PKPushCredentials,
                      for type: PKPushType) {
        let token = credentials.token.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: "voipToken")
        register(token: token)
    }

    /// 把 token 报给电脑上的服务端
    func register(token: String) {
        guard !token.isEmpty else { return }
        guard let base = UserDefaults.standard.string(forKey: "serverURL"),
              let url = URL(string: base.trimmingCharacters(in: .whitespaces) + "/register") else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "token": token,
            "name": UIDevice.current.name
        ])
        URLSession.shared.dataTask(with: req).resume()
    }

    // MARK: - 收到来电推送
    func pushRegistry(_ registry: PKPushRegistry,
                      didReceiveIncomingPushWith payload: PKPushPayload,
                      for type: PKPushType,
                      completion: @escaping () -> Void) {
        let dict = payload.dictionaryPayload
        let title = (dict["title"] as? String) ?? "客服有新消息"
        let body = (dict["body"] as? String) ?? ""

        // 必须在 completion 之前报来电，否则系统会直接杀掉 App
        CallManager.shared.reportIncoming(title: title, body: body)
        completion()
    }

    func pushRegistry(_ registry: PKPushRegistry,
                      didInvalidatePushTokenFor type: PKPushType) {
        UserDefaults.standard.removeObject(forKey: "voipToken")
    }
}
