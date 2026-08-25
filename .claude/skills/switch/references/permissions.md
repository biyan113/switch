# 权限与安装路径

## 辅助功能权限（必需）

Switch 是 `LSUIElement` 应用，无 Dock 图标。切换窗口依赖辅助功能（AX）权限：

- 授权入口：系统设置 → 隐私与安全性 → 辅助功能 → Switch
- 应用内：圆点右键菜单 / 状态栏菜单 / 设置页都有「辅助功能权限…」入口
- `AccessibilityPermissionService` 每 1.5s 轮询权限变化，授权后自动重建 AX 观察者并刷新窗口列表

无权限时功能降级：只列 CG 窗口、点击仅激活应用本体。

## 关键坑：权限绑定可执行文件路径

辅助功能授权记录的是**可执行文件的路径**。两个后果：

1. **必须固定安装路径**：`/Applications/Switch.app`。若每次构建产物路径不同（Xcode 默认 DerivedData 路径含 build 时间戳），授权会反复失效，必须重新授权。
2. **必须用 run.sh 构建安装**（固定路径 + 稳定开发者签名 `Apple Development / Team 534WBL65N6`），不要直接 Xcode Run 或从 DerivedData 里跑。

授权后若辅助功能列表出现多个 Switch：删除路径含 `DerivedData` 的旧条目，只保留 `/Applications/Switch.app`，再重开一次开关。

## 屏幕录制权限（预留）

`PermissionState.screenCapture` 与 `ThumbnailProvider` 协议已定义，缩略图功能未实现。将来做窗口缩略图时需要屏幕录制权限。

## Apple Events（激活兜底用）

`SystemWindowActivator` 最后一招走 AppleScript 激活（微信特化），需要 Apple Events 权限。project.yml 已配 `INFOPLIST_KEY_NSAppleEventsUsageDescription`。

## 沙盒与签名

- `ENABLE_APP_SANDBOX: NO`（需要访问其他应用窗口）
- `ENABLE_HARDENED_RUNTIME: YES`
- 自动签名，Team `534WBL65N6`

## 权限相关文件

| 文件 | 作用 |
|------|------|
| `Infrastructure/Permissions/AccessibilityPermissionService.swift` | 授权/深链/轮询 |
| `Resources/Switch.entitlements` | 空 entitlements（当前无特殊权限声明） |
| `scripts/run.sh` | 固定路径安装脚本（权限不失效的关键） |
