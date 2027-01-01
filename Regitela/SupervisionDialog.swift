import Combine
import SwiftUI

/// Presenter for the supervision dialogs.
///
/// A plain SwiftUI overlay is used instead of the SwiftUI/UIKit alert: on
/// iOS 27 the system alert did not show up at all in this app, while an
/// in-hierarchy overlay always renders (same reasoning as the custom switch
/// that replaced UISwitch).
final class SupervisionDialog: ObservableObject {
    enum Kind {
        case enabled
        case failed
    }

    static let shared = SupervisionDialog()
    @Published var kind: Kind?

    private init() {}

    func show(_ kind: Kind) {
        print("supervised dialog: show \(kind == .enabled ? "enabled" : "failed")")
        if Thread.isMainThread {
            self.kind = kind
        } else {
            DispatchQueue.main.async { self.kind = kind }
        }
    }

    func dismiss() {
        print("supervised dialog: dismiss")
        if Thread.isMainThread {
            self.kind = nil
        } else {
            DispatchQueue.main.async { self.kind = nil }
        }
    }
}

struct SupervisionDialogView: View {
    let kind: SupervisionDialog.Kind
    let dismiss: () -> Void

    private var title: String {
        switch kind {
        case .enabled: return "受监管模式"
        case .failed: return "无法修改受监管模式"
        }
    }

    private var message: String {
        switch kind {
        case .enabled:
            return "已开启受监管模式。请退出「设置」后安装延迟描述文件。"
        case .failed:
            return "请尝试将 Bundle Identifier 改为证书 ID 后重新签名安装。请提前备份设备数据。"
        }
    }

    private var buttonTitle: String {
        switch kind {
        case .enabled: return "知道了"
        case .failed: return "知道了"
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: dismiss) {
                    Text(buttonTitle)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.accentColor.opacity(0.16))
                        )
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(20)
            .frame(maxWidth: 300)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
            .shadow(color: Color.black.opacity(0.25), radius: 20, x: 0, y: 8)
        }
    }
}
