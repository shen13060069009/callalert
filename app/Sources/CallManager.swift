import Foundation
import CallKit
import AVFoundation
import UIKit

/// 把 VoIP 推送渲染成系统级「来电」：全屏、锁屏也弹、可接听 / 挂断
final class CallManager: NSObject {

    static let shared = CallManager()

    private let provider: CXProvider
    private var activeCallID: UUID?
    private var activeEventID: String = ""
    private var answered = false
    private var pendingJumpURL: URL?

    override init() {
        let config = CXProviderConfiguration(localizedName: "客服来电")
        config.supportsVideo = false
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.phoneNumber, .generic]
        config.includesCallsInRecents = true
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    // MARK: - 收到 VoIP 推送 → 上报来电

    func reportIncoming(caller: String, detail: String, eventID: String) {
        if let old = activeCallID {
            provider.reportCall(with: old, endedAt: Date(), reason: .remoteEnded)
            activeCallID = nil
        }

        let id = UUID()
        activeCallID = id
        activeEventID = eventID
        answered = false
        pendingJumpURL = nil

        let cleanCaller = caller.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)

        let update = CXCallUpdate()
        update.localizedCallerName = cleanCaller.isEmpty ? "客服来电" : cleanCaller
        // 副标题显示消息摘要（用 phoneNumber 类型的 handle 才能在来电界面露出来）
        update.remoteHandle = CXHandle(type: .phoneNumber, value: cleanDetail.isEmpty ? "有新消息" : cleanDetail)
        update.hasVideo = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false

        provider.reportNewIncomingCall(with: id, update: update) { [weak self] error in
            DispatchQueue.main.async {
                if let error = error {
                    if self?.activeCallID == id { self?.activeCallID = nil }
                    let text = "来电弹不出来：\(error.localizedDescription)"
                    Task { @MainActor in
                        AppStore.shared.showNotice(text, error: true)
                    }
                }
            }
        }
    }

    // MARK: - 接听后跳远控

    func requestJump(to url: URL, callID: UUID) {
        pendingJumpURL = url
        // 接听后 iOS 会把 App 拉到前台，给系统一点时间再唤起目标 App
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.attemptPendingJumpIfNeeded()
        }
        endCallLater(callID, after: 3.2)
    }

    /// App 回到前台 / 接听回调稍后都会调用，谁先到谁执行
    func attemptPendingJumpIfNeeded() {
        guard let url = pendingJumpURL else { return }
        pendingJumpURL = nil
        DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { ok in
                if !ok {
                    let text = "已接听，但没能跳到远控 App（确认手机上装了它）"
                    Task { @MainActor in
                        AppStore.shared.softJumpURL = url
                        AppStore.shared.showNotice(text, error: true)
                    }
                }
            }
        }
    }

    private func endCallLater(_ callID: UUID, after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self else { return }
            self.provider.reportCall(with: callID, endedAt: Date(), reason: .remoteEnded)
            if self.activeCallID == callID { self.activeCallID = nil }
        }
    }

    private func report(_ action: String) {
        let eid = activeEventID
        guard !eid.isEmpty else { return }
        Task { @MainActor in
            AppStore.shared.reportEvent(id: eid, action: action)
        }
    }
}

extension CallManager: CXProviderDelegate {

    func providerDidReset(_ provider: CXProvider) {
        activeCallID = nil
        pendingJumpURL = nil
        answered = false
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        action.fulfill()
        answered = true
        report("answered")
        let callID = action.callUUID
        Task { @MainActor in
            if let url = AppStore.shared.jumpURL {
                self.requestJump(to: url, callID: callID)
            } else {
                self.endCallLater(callID, after: 3.5)
            }
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        action.fulfill()
        if !answered { report("declined") }
        if activeCallID == action.callUUID { activeCallID = nil }
        pendingJumpURL = nil
        answered = false
    }

    func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // 这不是真通话，没有音频要播
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    }
}
