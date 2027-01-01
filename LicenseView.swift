import SwiftUI
import UIKit

/// 离线一机一码激活门禁：未激活时不展示任何功能界面。
struct LicenseGate<Content: View>: View {
    @State private var activated = CBNLicense.shared().checkActivated()
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        Group {
            if activated {
                content()
            } else {
                LicenseActivateView { activated = true }
            }
        }
    }
}

private struct LicenseActivateView: View {
    let onActivated: () -> Void

    @State private var code = ""
    @State private var errorText: String?
    @State private var copied = false

    private let license = CBNLicense.shared()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 8) {
                    Image("Logo")
                        .resizable()
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text("小旺数码 · 延迟升级")
                        .font(.title2.bold())
                    Text("离线一机一码激活")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)

                VStack(alignment: .leading, spacing: 10) {
                    Text("本机设备码")
                        .font(.headline)
                    HStack {
                        Text(license.currentDeviceCode())
                            .font(.system(.body, design: .monospaced).bold())
                        Spacer()
                        Button {
                            UIPasteboard.general.string = license.currentDeviceCode()
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                        } label: {
                            Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                                .font(.subheadline)
                        }
                        .glassButtonStyle()
                    }
                    Text("把设备码发给作者换取激活码，一机一码，离线校验。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 18)

                VStack(alignment: .leading, spacing: 10) {
                    Text("输入激活码")
                        .font(.headline)
                    TextField("XXXX-XXXX-XXXX-XXXX", text: $code)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .keyboardType(.asciiCapable)
                    if let errorText = errorText {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                    Button {
                        var msg: NSString?
                        if license.activate(withCode: code, error: &msg) {
                            onActivated()
                        } else {
                            errorText = (msg as String?) ?? "激活失败"
                        }
                    } label: {
                        Text("激活")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .glassButtonStyle()
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 18)
            }
            .padding(16)
        }
        .background(GlassBackdrop())
        .navigationTitle("激活")
        .navigationBarTitleDisplayMode(.inline)
    }
}
