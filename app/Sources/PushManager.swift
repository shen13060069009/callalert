import Foundation
import PushKit
import UIKit

/// 负责向系统要 VoIP 推送凭证，并在收到推送时交给 CallManager 弹来电
final class PushManager: NSObject, PKPushRegistryDelegate {

    static let shared = PushManager()
    private var registry: PKPushRegistry?
    private var started = false

    func start() {
        if started { return }
        started = true
        let r = PKPushRegistry(queue: .main)
        r.delegate = self
        r.desiredPushTypes = [.voIP]
        registry = r
    }

    // MARK: - 拿到 / 失去 token

    func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
        let token = credentials.token.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: "voipToken")
        Task { @MainActor in
            AppStore.shared.handleVoipToken(token)
        }
    }

    func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
        UserDefaults.standard.removeObject(forKey: "voipToken")
        Task { @MainActor in
            AppStore.shared.handleVoipInvalidated()
        }
    }

    // MARK: - 收到 VoIP 推送

    func pushRegistry(_ registry: PKPushRegistry,
                      didReceiveIncomingPushWith payload: PKPushPayload,
                      for type: PKPushType,
                      completion: @escaping () -> Void) {
        // 必须在 completion 之前上报来电，否则系统会直接杀掉 App
        handle(payload: payload)
        completion()
    }

    // iOS 11/12 的旧回调签名，保留以兼容
    func pushRegistry(_ registry: PKPushRegistry,
                      didReceiveIncomingPushWith payload: PKPushPayload,
                      for type: PKPushType) {
        handle(payload: payload)
    }

    private func handle(payload: PKPushPayload) {
        let dict = payload.dictionaryPayload
        let caller = (dict["device"] as? String) ?? (dict["title"] as? String) ?? "客服来电"
        let detail = (dict["body"] as? String) ?? (dict["detail"] as? String) ?? ""
        let eventID = (dict["id"] as? String) ?? ""
        CallManager.shared.reportIncoming(caller: caller, detail: detail, eventID: eventID)
    }
}
