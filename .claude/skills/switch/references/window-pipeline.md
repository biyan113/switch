# 窗口采集管线

窗口快照 = CGWindowList（快速、全量）+ AX（详细、需权限）双通道合并。

## 流程

```
WindowSnapshotService.createSnapshot()   (actor，单飞行)
  ├─ CGWindowProvider.fetchWindows()     后台线程读 CGWindowListCopyWindowInfo
  │    （onScreen + 离屏/最小化两次读取，按 windowID 去重）
  ├─ NSWorkspace.runningApplications     建 PID → NSRunningApplication 映射
  ├─ 按 PID 并行 AX 扫描（withTaskGroup）
  │     AXWindowProvider.fetchWindows(pid, timeoutHint: 0.35)
  │     每 PID 有独立超时预算，卡死进程被 IPC 层限住
  │     第一层过滤 systemHelperPIDs（不可交互的 XPC/Remote Service 不扫）
  ├─ WindowMatcher.merge(cgWindows, axWindows)   按 PID 合并
  ├─ WindowFilter.shouldInclude(...)     过滤噪音（见下）
  ├─ 无 AX 权限降级：只列 CG 窗口（matchConfidence = .low）
  ├─ 按 WindowIdentity 去重
  └─ 只保留 isOnScreen || isMinimized || isHidden 的窗口
```

## 合并匹配（WindowMatcher）

对每个 CG 窗口按置信度从高到低找 AX 窗口配对：

| 置信度 | 条件 |
|--------|------|
| exact  | 同 PID + 标题完全相同 + 位置容差 2pt |
| high   | 同 PID + 标题归一化相同，或位置容差 8pt |
| medium | 打分制（标题 +40/+30、位置 +25，≥25 分），或该 PID 仅一个候选 |
| low    | 仅 CG（无 AX 配对） |

剩余未配对的 AX 窗口单独成条（如最小化后 CG 信息不全），置信度 medium。

## 过滤规则（WindowFilter）

- 自身 PID、自身 bundle ID
- 用户设置 `ignoredBundleIdentifiers` / `ignoredTitleKeywords`
- `ignoreSystemHelperWindows`（默认开）：
  - `systemBundlePrefixes` 前缀清单（ControlCenter、NotificationCenterUI、Dock、Spotlight、密码管理器 AutoFill 全家、输入法、WidgetKit、1Password/Bitwarden/LastPass/Dashlane 等）
  - `builtInIgnoredOwnerNames` 显示名清单（含「密码」特判避免误伤）
  - `builtInIgnoreKeywords` 标题关键词（autofill/验证码/passkey/touch id 等）
- layer != 0 过滤（只留普通窗口层）
- 尺寸 < 50×50、alpha < 0.05 过滤

> 无 bundle ID 的 XPC 服务：通过 CGWindow ownerName 判定，所以 CG 层的 ownerName 很关键。

## 快照一致性

- **单飞行（SnapshotFlight）**：actor 内所有调用方共享同一个物理扫描 Task；设置变更时（`settingsRevision` 变化）丢弃旧结果，只重扫一次，所有等待者加入新扫描
- **applySnapshot 对比**：`stableContentKey`（bundle/PID/标题/cgWindowID/frame/display/状态/别名）完全一致则不替换列表，避免 UI 闪烁；选中项通过 cgWindowID 保持

## 性能与刷新

- AX 每 PID 超时预算 0.35s（fetchWindows timeoutHint），总扫描带 deadline，超时即放弃该 PID
- 刷新防抖（WindowRefreshCoordinator）：manual/panelOpened 40ms、displayChanged 200ms、workspaceEvent 600ms、axEvent 900ms、timer 0
- 30 秒定时刷新（AppLifecycleController idleTimer）
- AX 事件只监听「增删/最小化/焦点变化」，不监听移动缩放/标题变化（太吵）

## 已知取舍

- 标题变化在打开面板时重扫获得，事件驱动不跟
- 隐藏的应用窗口**不显示在列表**（隐藏 = 从列表消失；想恢复从 Dock/Spotlight 重新激活）
- 无 AX 权限时（CG-only 降级路径）无法区分「最小化」与其它离屏窗口（其它 Space 等），保留全部离屏窗口保证最小化窗口可切换，但无法标注最小化状态；点击切换降级为「激活应用本体」
