import Foundation

struct RegisteredDevice: Codable, Identifiable {
    var id: String { name + hint }
    var name: String
    var hint: String
    var updatedAt: Double?
    var current: Bool?
}

struct APNsInfo: Codable {
    var env: String?
    var bundleId: String?
}

struct ServerStatus: Codable {
    var ok: Bool
    var version: String?
    var time: Double?
    var registered: Bool?
    var registeredAt: Double?
    var devices: [RegisteredDevice]?
    var channels: [String]?
    var disabled: [String]?
    var apns: APNsInfo?
}

struct CallEvent: Codable, Identifiable {
    var id: String
    var ts: Double
    var device: String
    var detail: String
    var status: String
    var reason: String?
}

struct EventsResponse: Codable {
    var ok: Bool
    var events: [CallEvent]?
}

struct NotifyResultItem: Codable {
    var ok: Bool
    var status: Int?
    var reason: String?
}

struct NotifyResponse: Codable {
    var ok: Bool?
    var sent: Int?
    var okCount: Int?
    var skipped: Bool?
    var message: String?
    var error: String?
    var results: [NotifyResultItem]?
}

struct RegisterResponse: Codable {
    var ok: Bool?
    var registered: Bool?
    var devices: Int?
    var error: String?
}

struct Diagnostics {
    var appVersion: String = "—"
    var build: String = "—"
    var bundleId: String = "—"
    var profileAppId: String = "—"
    var profileTeam: String = "—"
    var profileExpiry: String = "—"
    var apsEnvironment: String = "未知"
    var profileFound: Bool = false

    var pushEntitlementOK: Bool {
        apsEnvironment == "development" || apsEnvironment == "production"
    }

    static func load() -> Diagnostics {
        var d = Diagnostics()
        let info = Bundle.main.infoDictionary
        d.appVersion = (info?["CFBundleShortVersionString"] as? String) ?? "—"
        d.build = (info?["CFBundleVersion"] as? String) ?? "—"
        d.bundleId = (info?["CFBundleIdentifier"] as? String) ?? "—"

        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<plist".utf8)),
              let end = data.range(of: Data("</plist>".utf8)) else {
            d.apsEnvironment = "缺失"
            return d
        }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            d.apsEnvironment = "缺失"
            return d
        }
        d.profileFound = true
        if let ents = plist["Entitlements"] as? [String: Any] {
            d.apsEnvironment = (ents["aps-environment"] as? String) ?? "缺失"
            d.profileAppId = (ents["application-identifier"] as? String) ?? "—"
        } else {
            d.apsEnvironment = "缺失"
        }
        if let team = plist["TeamIdentifier"] as? [String], let first = team.first {
            d.profileTeam = first
        }
        if let exp = plist["ExpirationDate"] as? Date {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            d.profileExpiry = f.string(from: exp)
        }
        return d
    }
}
