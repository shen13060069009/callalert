import Foundation
import CallKit
import AVFoundation

/// 把推送渲染成"真的来电"：全屏、锁屏也弹、可接听/挂断
final class CallManager: NSObject {

    static let shared = CallManager()

    private let provider: CXProvider
    private var currentCallID: UUID?
    private var lastMessage: (title: String, body: String) = ("", "")

    override init() {
        let config = CXProviderConfiguration(localizedName: "客服来电")
        config.supportsVideo = false
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        config.includesCallsInRecents = true
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    func reportIncoming(title: String, body: String) {
        lastMessage = (title, body)

        // 上一通还没结束，先挂掉，避免连不上
        if let old = currentCallID {
            provider.reportCall(with: old, endedAt: Date(), reason: .remoteEnded)
            currentCallID = nil
        }

        let id = UUID()
        currentCallID = id

        let update = CXCallUpdate()
        update.localizedCallerName = title
        update.remoteHandle = CXHandle(type: .generic, value: title)
        update.hasVideo = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false

        provider.reportNewIncomingCall(with: id, update: update) { [weak self] error in
            if error != nil {
                self?.currentCallID = nil
            }
        }
    }
}

extension CallManager: CXProviderDelegate {

    func providerDidReset(_ provider: CXProvider) {
        currentCallID = nil
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        // 这不是真的通话，只是提醒：接听后停 3 秒自动结束
        action.fulfill()
        let id = action.callUUID
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            provider.reportCall(with: id, endedAt: Date(), reason: .remoteEnded)
            self.currentCallID = nil
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        action.fulfill()
        currentCallID = nil
    }

    func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // 没有真实音频，保持静默即可
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    }
}
