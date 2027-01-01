# 小旺数码 · 延迟升级 (XWOTADelay)

整合版 iOS 延迟 OTA 工具：以「小旺数码 OTADelay 3.2」的自有延迟描述文件为基础，合并 Regitela-DelayOTA 的实时延迟 OTA 资源、到期倒计时和受监管模式开关，并移除上游多语言、教程弹窗、第三方频道链接、关于/致谢、日志导出等杂项。

## 功能
- 离线一机一码激活（统一 `CBNLicense` 模块，Keychain 保存，无网络上报）
- 延迟 OTA 截止时间倒计时（实时源 `dhinakg.github.io/check-pallas/minified-v3.json`，断网自动用内置快照）
- 受监管模式开关（写入 `CloudConfigurationDetails.plist`，仅适用于未被 MDM 管理的设备）
- 小旺数码固定延迟描述文件（内置 iOS/iPadOS 18.7.8 90 天延迟模板，来自 OTADelay 3.2）
- 实时延迟 OTA 描述文件下载/安装与分享，历史版本折叠展示

## 授权
设备码 = `SHA256(IDFV + "|" + salt)` 前 8 字节 → `XXXX-XXXX-XXXX-XXXX`（大写）
激活码 = `HMAC-SHA256(独立密钥, 带连字符设备码)` 前 8 字节 → `XXXX-XXXX-XXXX-XXXX`（大写）
与「小旺数码 · 发码」纯静态页 `PRODUCTS` 中本产品 `engine: "hmac16"` 逐字节一致。
独立密钥与盐仅存在于 `CBNLicense.m` 与发码台配置中。

## 构建（Codemagic）

本工程根目录自带 `codemagic.yaml` 与 `build_codemagic.sh`：

1. 将本目录全部内容上传到 GitHub 公开仓库的 `main` 分支根目录（确保 `codemagic.yaml` 在仓库根目录）。
2. 在 Codemagic 中新建 App，连接该仓库，选择 `codemagic.yaml` 的 `build-unsigned-ipa` 工作流，点击 Start build（mac_mini_m2）。
3. 构建完成后在 Build artifacts 下载：
   - `XWOTADelay_<version>.ipa`：未签名，保留 App Group 权限，需用 iLoader / AltStore Classic 安装
   - `XWOTADelay_<version>.tipa`：TrollStore 版，含私有权限

同时保留 `.github/workflows/build.yml` 供 GitHub Actions 使用。

## 来源与许可
- 上游 Regitela-DelayOTA (`TrollStoreX/Regitela-DelayOTA`) 与 Regitela (`ichitaso/Regitela`)：GPL-3.0
- 延迟 OTA 数据源：`dhinakg.github.io/delayed-otas.html`
- 本衍生作品以 GPL-3.0-or-later 授权
