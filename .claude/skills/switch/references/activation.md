# 窗口激活策略

`SystemWindowActivator` 负责把目标窗口带到前台。微信等 Electron/跨层应用对常规激活不敏感，所以做了多层兜底。

## 按窗口激活（activate）

1. 无 AX 权限 → 降级为「激活应用本体」
2. `resolveElement` 按 PID+标题+frame 打分重找 AX 窗口（跨 actor 不能传 AXUIElement）
3. 恢复最小化（kAXMinimized = false）
4. `app.unhide()`（若应用被隐藏）
5. `NSApp.deactivate()` + `NSApp.yieldActivation(to: app)`（主动让出 Switch 自己的激活权）
6. `app.activate()`，失败则 `activate(options: [.activateAllWindows])`
7. `kAXRaiseAction`；失败则补设 kAXMain/kAXFocused 再 activate
8. 仍非前台 → `openApplication` 强拉（activate 异步，之后补一次 raise）

## 按应用激活（activateApplication）

用于激活应用本体（不指定子窗口）。走 `resolveRunningApplication`：

1. 优先真实窗口 PID（要求 bundle ID 一致，避免 PID 复用串应用）
2. 按 bundle ID 匹配，优先 `.regular` 激活策略实例（避开 helper）
3. 按显示名匹配，同样优先 regular

启动未运行的应用：bundle ID → URL，或按名称找 `/Applications/<名>.app`（含微信路径兜底 `/Applications/WeChat.app`）。

## 兜底链条（微信特化）

`activate` 之后若目标仍不是前台：

1. **等 80ms 再查**（避开 hide 面板/activate 竞态）
2. 仍不是前台 → `bringApplicationToFront` 再拉一次
3. 再等 60ms → **AppleScript activate**（`tell application id "..." to activate`，对微信非常有效；需要 Apple Events 权限，entitlements 里有 NSAppleEventsUsageDescription）

## 辅助函数

- `restoreMainWindowsIfNeeded`：恢复该应用主/标准/对话框窗口的最小化（跳过工具条/浮层），顺序对微信很重要——先恢复最小化再抢激活
- `raiseStandardWindows`：按面积从大到小 raise 该应用的标准窗口（跳过 floating/systemDialog，微信小浮窗放最后），主窗口优先；先 raise 小的再 raise 大的保证最大的在最前，只处理前 6 个

## 日志

OSLog category `Activation`。微信类强制拉取会打 `warning` 级「Reinforcing activation」。
