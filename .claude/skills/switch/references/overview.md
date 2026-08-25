# 项目概览与架构

## 用途

Switch 是 macOS 桌面窗口切换器（Floater 的精简副本）：

1. 屏幕上有一个可自由拖动的圆点浮标（NSStatusBar level 的透明 NSPanel）
2. 点击圆点 → 在圆点旁弹出窗口列表（毛玻璃卡片 NSPanel）
3. 点击某窗口 → 激活该窗口并隐藏列表
4. 菜单栏有状态栏图标（显示全部窗口 / 圆点开关 / 权限 / 设置 / 退出）

## 技术栈

- Swift 6，`SWIFT_STRICT_CONCURRENCY: complete`（全项目严格并发）
- SwiftUI + AppKit 混编（面板、拖拽、AX、CG 走 AppKit）
- XcodeGen 生成 `Switch.xcodeproj`（`project.yml` 为真相源，xcodeproj 不提交）
- macOS 14.0+，`LSUIElement`（无 Dock 图标，accessory 激活策略）
- 无第三方依赖

## 分层结构

```
App/             启动与生命周期
  SwitchApp.swift          @main，Settings 场景
  AppDelegate.swift        applicationDidFinishLaunching → 装配环境
  AppEnvironment.swift     依赖容器：state/snapshot/activator/权限/状态栏/观察者
  AppLifecycleController   总调度：启动、切换面板、刷新、外部点击、状态栏回调
  AppState.swift           @Observable 全局状态（窗口列表、选中项、设置、权限）

Domain/          领域模型与规则（无 AppKit 依赖）
  Models/          AppSettings、WindowItem/WindowIdentity、PermissionState
  Protocols/       WindowRepository / WindowActivator / ThumbnailProvider
  Search/          SearchScorer 搜索评分（预留，UI 未接线）

Infrastructure/  系统能力封装
  WindowSystem/    CGWindowProvider（CGWindowList 采集）
                   AXWindowProvider（AX 采集 + 元素解析，带超时预算）
                   WindowMatcher（CG/AX 合并与置信度）
                   WindowFilter（系统辅助进程/噪音过滤清单）
                   WindowSnapshotService（actor 快照，单飞行共享扫描）
                   SystemWindowActivator（激活器）
  Permissions/     AccessibilityPermissionService（授权/轮询/深链）
  Observers/       WorkspaceObserver / DisplayObserver / AccessibilityObserver（AX 事件）
                   WindowRefreshCoordinator（按原因防抖）
  Persistence/     SettingsStore（UserDefaults JSON）

Presentation/     UI
  FloatingButton/  圆点浮标（Panel + SwiftUI View + 透明 HostingView）
  Switcher/        窗口列表面板（Panel + Controller + SwitcherView + WindowRowView）
                   WindowRowView 每行右侧有控制按钮：显示-隐藏切换 / 关闭；右键条目=从列表隐藏(持久忽略)（设置页可开关按钮显隐）
  Settings/        设置页（SettingsView + SettingsWindowController 自建窗口）
  Components/      AppIconView（图标）、GlassBackground（毛玻璃圆角卡片）

Services/         StatusBarService（菜单栏）、IconCache（图标归一化）、Logger（OSLog）
```

## 核心流程

1. **启动**：`AppDelegate` 创建 `AppEnvironment`（全部依赖一次装配）→ `AppLifecycleController.start()`
2. **采集**：`WindowSnapshotService.createSnapshot()` 在后台并行读取 CG 窗口列表 + 按 PID 并行扫 AX（带 0.35s 超时预算），`WindowMatcher` 按标题/位置合并成 `WindowItem` 列表，`WindowFilter` 过滤系统辅助进程与噪音
3. **展示**：`AppState.applySnapshot` 对比 `stableContentKey` 决定是否替换列表；`SwitcherView` 按应用分组渲染
4. **激活**：点击窗口 → `SystemWindowActivator.activate`（见 activation.md）
5. **刷新**：工作区/显示器/AX 事件/30s 定时 → `WindowRefreshCoordinator` 按原因防抖后重扫

## 设计要点

- **稳定身份**：`WindowIdentity` 由 bundle ID + PID + 归一化标题 + 窗口 frame 签名组成，不单独依赖标题或 PID，避免同名窗口混淆与 PID 复用
- **单飞行快照**：同一时刻只有一个物理 CG/AX 扫描任务，所有调用方共享结果；扫描期间设置变更会丢弃旧结果自动重扫
- **AX 超时预算**：AX 同步消息无法被 Task 取消，改为给每个 AX 元素设置递减的 messaging timeout，卡死进程被限制在 IPC 层
- **权限降级**：无 AX 权限时至少列出 CG 窗口、点击仅激活应用本体
- **设置窗口自建**：`SettingsWindowController` 用 NSWindow 承载 SettingsView，不用 SwiftUI Settings scene——accessory(LSUIElement)应用没有 key window 时 `sendAction(Selector("showSettingsWindow:"))` 沿 responder chain 找不到 handler 会静默失败（右键/状态栏「设置…」曾因此无反应）
- **条目控制按钮**：`SystemWindowActivator` 提供 close/minimize/restore；close 用 AX "AXClose"（非标准常量，字符串字面量），失败走 System Events AppleScript 兜底；minimize/restore 设 kAXMinimizedAttribute；**隐藏=条目右键菜单**（按钮太易误触，用户要求移入右键）：加入忽略列表（ignoredBundleIdentifiers / ignoredApplicationNames），持久化 UserDefaults，设置页「已隐藏的应用」可恢复；忽略列表同时被 WindowFilter 和 AccessibilityObserver 使用。用户明确不要最大化功能（zoom 相关代码已删）。**控制按钮点击走乐观更新**（AppState.updateWindow/removeWindow 先本地生效，后台快照 key 一致不替换列表，避免条目刷新闪烁）；AppSettings 用自定义 Codable（decodeIfPresent + 默认值），新增字段不会重置旧设置
