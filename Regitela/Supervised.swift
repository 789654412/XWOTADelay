import SwiftUI
import Foundation

// An extension for the whole container can't write in ConfigurationProfiles,
// so it's issued for the directory itself.
private let supervisedPlist = ContainerPlist(
    container: "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles",
    relativePath: "CloudConfigurationDetails.plist"
)
private let supervisedKey = "IsSupervised"

private enum SupervisedService {
    // TrollStore 安装的 App 可以借助 persona spawn 以 uid 0 运行内置 rgtroot，
    // 直接读写受保护 plist，绕开 iOS 26/27 上可能失效的用户态沙盒逃逸。
    private static func rootResult(_ args: [String]) -> [String: Any]? {
        guard let helper = Bundle.main.url(forResource: "rgtroot", withExtension: nil) else {
            return nil
        }
        return rgt_spawn_root(helper.path, args)
    }

    private static func rootStatus(_ result: [String: Any]?) -> Int? {
        guard let value = result?["status"] as? NSNumber else { return nil }
        return value.intValue
    }

    private static func rootError(_ result: [String: Any]?) -> String {
        return (result?["stderr"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "未知错误"
    }

    private static func readDictViaRoot() throws -> ([String: Any], PropertyListSerialization.PropertyListFormat) {
        let result = rootResult(["supervised-read", supervisedPlist.path])
        guard rootStatus(result) == 0,
              let out = result?["stdout"] as? String,
              let data = Data(base64Encoded: out.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw NSError(domain: "XWOTADelay", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "root 读取失败：" + rootError(result)
            ])
        }
        var format = PropertyListSerialization.PropertyListFormat.binary
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: &format),
              let dict = object as? [String: Any] else {
            throw NSError(domain: "XWOTADelay", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "root 读取的 plist 无法解析"
            ])
        }
        return (dict, format)
    }

    private static func writeViaRoot(_ dict: [String: Any], format: PropertyListSerialization.PropertyListFormat) throws {
        let data = try PropertyListSerialization.data(fromPropertyList: dict, format: format, options: 0)
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("xw-supervised-" + UUID().uuidString + ".plist")
        try data.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let result = rootResult(["supervised-write", supervisedPlist.path, tmp.path])
        guard rootStatus(result) == 0 else {
            throw NSError(domain: "XWOTADelay", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "root 写入失败：" + rootError(result)
            ])
        }
    }

    private static func applySupervision(_ dict: inout [String: Any], enabled: Bool) {
        if enabled {
            dict[supervisedKey] = true
            // Complete the supervision record: some devices show the
            // supervised banner from IsSupervised alone but ignore
            // supervised-only restrictions (the OTA delay becomes
            // 0 days) when the organization name is missing.
            dict["OrganizationName"] = "小旺数码"
            dict["ConfigurationWasApplied"] = true
        } else {
            dict.removeValue(forKey: supervisedKey)
            if dict["OrganizationName"] as? String == "小旺数码" {
                dict.removeValue(forKey: "OrganizationName")
            }
        }
    }

    static func read() throws -> Bool {
        if let (dict, _) = try? readDictViaRoot() {
            return (dict[supervisedKey] as? Bool) ?? false
        }
        return try supervisedPlist.withAccess {
            let (dict, _) = try supervisedPlist.read()
            return (dict[supervisedKey] as? Bool) ?? false
        }
    }

    static func write(_ enabled: Bool) throws {
        if let (existing, format) = try? readDictViaRoot() {
            var dict = existing
            applySupervision(&dict, enabled: enabled)
            try writeViaRoot(dict, format: format)
        } else {
            try supervisedPlist.withAccess {
                var (dict, format) = try supervisedPlist.read()
                applySupervision(&dict, enabled: enabled)
                do {
                    try supervisedPlist.write(dict, format: format)
                } catch {
                    throw NSError(domain: "XWOTADelay", code: 1, userInfo: [
                        NSLocalizedDescriptionKey: describeError(error) + "\n" + supervisedPlist.diagnostics()
                    ])
                }
            }
        }
        // Read back so the switch only reports the state that actually stuck.
        let actual = try read()
        guard actual == enabled else {
            let expectedText = enabled ? "开" : "关"
            let actualText = actual ? "开" : "关"
            throw NSError(domain: "XWOTADelay", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "写入校验不一致：预期 \(expectedText)，实际 \(actualText)。"
            ])
        }
    }
}

struct SupervisedCard: View {
    private enum Mode { case unknown, on, off }

    @State private var mode: Mode = .unknown
    @State private var status: String?
    @State private var failed = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { mode == .on },
                set: { apply($0) }
            )) {
                Label("受监管模式", systemImage: "checkmark.shield")
                    .font(.headline)
            }
            .toggleStyle(RGTSwitchToggleStyle())
            .disabled(mode == .unknown || busy)

            HStack(spacing: 8) {
                Text(modeText)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if busy {
                    ProgressView()
                }
                Spacer()
                Button {
                    refresh()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .font(.subheadline)
                }
                .disabled(busy)
            }

            Text("已被 MDM 管理的设备请勿开启；开启后请退出「设置」再重新打开以生效。")
                .font(.footnote)
                .foregroundColor(.secondary)

            if let status = status {
                Text(status)
                    .font(.footnote)
                    .foregroundColor(failed ? .red : .secondary)
            }
        }
        .padding(16)
        .glassCard()
        .onAppear { refresh() }
    }

    private var modeText: String {
        switch mode {
        case .unknown: return "未知"
        case .on: return "已开启"
        case .off: return "已关闭"
        }
    }

    private func report(_ message: String, failed: Bool) {
        status = message
        self.failed = failed
        print("supervised: " + message)
    }

    private func refresh() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try SupervisedService.read() }
            DispatchQueue.main.async {
                switch result {
                case .success(let enabled):
                    mode = enabled ? .on : .off
                    status = nil
                    failed = false
                    print("supervised: state is \(enabled ? "ON" : "OFF")")
                case .failure(let error):
                    mode = .unknown
                    report("读取失败：\(describeError(error))", failed: true)
                }
                busy = false
            }
        }
    }

    private func apply(_ enabled: Bool) {
        guard !busy, mode != .unknown else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try SupervisedService.write(enabled) }
            // On failure re-read so the switch falls back to the real state.
            var actual: Bool?
            if case .failure = result {
                actual = try? SupervisedService.read()
            }
            DispatchQueue.main.async {
                switch result {
                case .success:
                    mode = enabled ? .on : .off
                    report(enabled
                           ? "已设为开启，请退出「设置」后安装延迟描述文件。"
                           : "已设为关闭，请退出「设置」以生效。",
                           failed: false)
                    if enabled { SupervisionDialog.shared.show(.enabled) }
                case .failure(let error):
                    report("写入失败：\(error.localizedDescription)", failed: true)
                    if let actual = actual {
                        mode = actual ? .on : .off
                    } else {
                        mode = .unknown
                    }
                    SupervisionDialog.shared.show(.failed)
                }
                busy = false
            }
        }
    }
}
