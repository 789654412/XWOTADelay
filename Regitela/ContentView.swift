import SwiftUI
import UIKit
import Combine

struct ContentView: View {
    var body: some View {
        NavigationView {
            LicenseGate {
                HomeView()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

private struct HomeView: View {
    @StateObject private var store = DelayedOTAStore()
    @ObservedObject private var supervisionDialog = SupervisionDialog.shared
    @State private var showDeactivate = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("小旺数码 · 延迟升级")
                        .font(.system(size: 28, weight: .heavy))
                        .frame(maxWidth: .infinity, alignment: .center)

                    CountdownCard(store: store)

                    SupervisedCard()

                    FixedProfileCard()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("实时延迟 OTA 资源")
                            .font(.title3.bold())

                        if store.isLoading && store.categories.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载…")
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                        } else if let error = store.errorMessage, store.categories.isEmpty {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red)
                            Button("重试") { store.load(force: true) }
                                .glassButtonStyle()
                        } else {
                            ForEach(store.homeCategories) { category in
                                DelayedOTACategorySection(category: category, store: store)
                            }
                            if !store.oldCategories.isEmpty {
                                DisclosureGroup("更多历史版本") {
                                    ForEach(store.oldCategories) { category in
                                        DelayedOTACategorySection(category: category, store: store)
                                    }
                                }
                                .padding(16)
                                .glassCard(cornerRadius: 18)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("设备码：\(CBNLicense.shared().currentDeviceCode())")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                        Text("授权状态：\(CBNLicense.shared().activationSummaryText() ?? "未激活")")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Button("注销激活") { showDeactivate = true }
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                }
                .padding(16)
            }
            .background(GlassBackdrop())

            if let kind = supervisionDialog.kind {
                SupervisionDialogView(kind: kind) {
                    supervisionDialog.dismiss()
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .navigationTitle("小旺数码")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    store.load(force: true)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .glassButtonStyle()
                .accessibilityLabel("刷新")
            }
        }
        .onAppear { store.load() }
        .alert(isPresented: $showDeactivate) {
            Alert(
                title: Text("注销激活"),
                message: Text("注销后需要重新输入激活码，确定继续？"),
                primaryButton: .destructive(Text("确定")) {
                    CBNLicense.shared().deactivate()
                    exit(0)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }
}

// MARK: - Countdown

private struct CountdownCard: View {
    @ObservedObject var store: DelayedOTAStore
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("延迟 OTA 截止时间", systemImage: "timer")
                .font(.headline)

            VStack(spacing: 12) {
                ForEach(Array(store.countdownEntries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { Divider() }
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.platform) \(entry.version)")
                                .font(.title3.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if let build = entry.build, !build.isEmpty {
                                Text("(\(build))")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            if let expiry = entry.expiry {
                                Text("截止 \(formatDateShortTime(expiry))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        Text(remainingText(until: entry.expiry, now: now))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundColor(remainingColor(until: entry.expiry, now: now))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .layoutPriority(1)
                    }
                }
                if store.countdownEntries.isEmpty {
                    Text(store.isLoading ? "加载中…" : "暂无截止时间数据，下拉刷新")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .onReceive(timer) { date in now = date }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func remainingText(until expiry: Date?, now: Date) -> String {
        guard let expiry = expiry else { return "—" }
        let seconds = Int(expiry.timeIntervalSince(now))
        if seconds <= 0 { return "已过期" }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if days > 0 {
            return String(format: "%d天 %02d:%02d:%02d", days, hours, minutes, secs)
        }
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    private func remainingColor(until expiry: Date?, now: Date) -> Color {
        guard let expiry = expiry else { return .secondary }
        let seconds = expiry.timeIntervalSince(now)
        if seconds < 3 * 86400 { return .red }
        if seconds < 7 * 86400 { return .orange }
        return .primary
    }
}

// MARK: - 小旺数码固定延迟描述文件（来自 OTADelay 3.2）

private struct FixedProfileCard: View {
    @State private var errorText: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("小旺数码固定延迟 · iOS/iPadOS 18.7.8", systemImage: "shield.lefthalf.filled")
                .font(.headline)
            Text("安装内置 90 天延迟描述文件（小旺数码版），适用于支持 iOS 18.7.8 的设备。")
                .font(.footnote)
                .foregroundColor(.secondary)
            if let errorText = errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundColor(.red)
            }
            Button {
                install()
            } label: {
                HStack {
                    if busy { ProgressView() }
                    Text("安装固定延迟描述文件")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .glassButtonStyle()
            .disabled(busy)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18)
    }

    private func install() {
        guard !busy else { return }
        busy = true
        errorText = nil
        let name = UIDevice.current.userInterfaceIdiom == .pad
            ? "XWDelay_iPadOS18.7.8" : "XWDelay_iOS18.7.8"
        guard let source = Bundle.main.url(forResource: name, withExtension: "mobileconfig") else {
            errorText = "内置描述文件缺失"
            busy = false
            return
        }
        do {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let target = documents.appendingPathComponent("\(name).mobileconfig")
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            try FileManager.default.copyItem(at: source, to: target)
            try ProfileInstaller.shared.install(profileAt: target)
        } catch {
            errorText = describeError(error)
        }
        busy = false
    }
}

// MARK: - Delayed OTA lists

struct DelayedOTACategorySection: View {
    let category: DelayedOTACategory
    @ObservedObject var store: DelayedOTAStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(category.localizedTitle)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(category.entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { Divider() }
                    DelayedOTAEntryRow(entry: entry, store: store)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct DelayedOTAEntryRow: View {
    let entry: DelayedOTAEntry
    @ObservedObject var store: DelayedOTAStore

    @State private var profileURL: ShareItem?
    @State private var profileError: String?
    @State private var busy = false
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.subheadline.weight(.medium))
                if entry.isLatest {
                    Text("最新可用")
                        .font(.caption)
                        .foregroundColor(.green)
                } else if let expiry = entry.expiry {
                    Text("截止 \(formatDateShortTime(expiry))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if let reason = entry.visibleDownloadUnavailableReason {
                    Text(reason)
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }

            Spacer()

            if let expiry = entry.expiry, !entry.isLatest {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(remainingDaysText(until: expiry, now: now))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundColor(expiry.timeIntervalSince(now) < 3 * 86400
                                         ? .red
                                         : (expiry.timeIntervalSince(now) < 7 * 86400 ? .orange : .secondary))
                    Text(remainingTimeText(until: expiry, now: now))
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                .padding(.trailing, 36)
            }

            if entry.canDownload {
                Button {
                    download()
                } label: {
                    if busy {
                        ProgressView()
                            .frame(width: 32, height: 30)
                    } else {
                        Image(systemName: "arrow.down.circle")
                            .font(.title3)
                            .frame(width: 32, height: 30)
                    }
                }
                .glassButtonStyle()
                .disabled(busy)
                .accessibilityLabel("安装")
                .contextMenu {
                    Button {
                        share()
                    } label: {
                        Label("分享描述文件", systemImage: "square.and.arrow.up")
                    }
                }
            } else {
                Image(systemName: "nosign")
                    .font(.title3)
                    .foregroundColor(Color.secondary.opacity(0.5))
                    .frame(width: 32, height: 30)
                    .accessibilityLabel("不支持")
            }
        }
        .padding(.vertical, 8)
        .onReceive(timer) { date in
            now = date
        }
        .sheet(item: $profileURL) { item in
            ShareSheet(items: [item.url])
        }
        .alert(isPresented: Binding(
            get: { profileError != nil },
            set: { if !$0 { profileError = nil } }
        )) {
            Alert(title: Text("下载描述文件"),
                  message: Text(profileError ?? ""),
                  dismissButton: .default(Text("好")) { profileError = nil })
        }
    }

    private func remainingDaysText(until expiry: Date, now: Date) -> String {
        let seconds = Int(expiry.timeIntervalSince(now))
        if seconds <= 0 { return "已过期" }
        return String(format: "%d天", seconds / 86400)
    }

    private func remainingTimeText(until expiry: Date, now: Date) -> String {
        let seconds = Int(expiry.timeIntervalSince(now))
        if seconds <= 0 { return "" }
        let rest = seconds % 86400
        return String(format: "%02d:%02d:%02d", rest / 3600, (rest % 3600) / 60, rest % 60)
    }

    private func download() {
        busy = true
        store.makeProfile(for: entry) { result in
            switch result {
            case .success(let url):
                do {
                    try ProfileInstaller.shared.install(profileAt: url)
                } catch {
                    profileError = describeError(error)
                }
            case .failure(let error):
                profileError = describeError(error)
            }
            busy = false
        }
    }

    private func share() {
        busy = true
        store.makeProfile(for: entry) { result in
            switch result {
            case .success(let url):
                profileURL = ShareItem(url: url)
            case .failure(let error):
                profileError = describeError(error)
            }
            busy = false
        }
    }
}
