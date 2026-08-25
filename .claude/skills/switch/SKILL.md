---
name: switch
description: Switch macOS 窗口切换器项目知识库。当用户请求：(1) 修改/调试窗口切换器代码 (2) 构建、安装或启动 Switch (3) 了解窗口采集、过滤、激活逻辑 (4) 处理辅助功能权限问题时触发。
version: 1.0.0
updated_at: 2026-08-25
created_at: 2026-08-25
---

# Switch 项目知识库

## 项目概览

- **用途**：macOS 桌面窗口切换器（Floater 精简版）。屏幕上一个可自由拖动的圆点浮标，点击列出已打开窗口，再点即切换。
- **技术栈**：Swift 6（`SWIFT_STRICT_CONCURRENCY: complete`）+ SwiftUI/AppKit 混编，macOS 14+，XcodeGen 生成工程
- **仓库**：局域网 Gitea `git@192.168.1.101:panw3i/switch.git`（私有）
- **安装路径**：`/Applications/Switch.app`，Bundle ID `com.switch.app`

## 参考文档

| 文档 | 说明 |
|------|------|
| [overview.md](references/overview.md) | 分层架构与核心流程 |
| [commands.md](references/commands.md) | 构建、安装、运行、Git 推送命令 |
| [window-pipeline.md](references/window-pipeline.md) | 窗口采集管线（CG+AX 双通道、合并、过滤） |
| [activation.md](references/activation.md) | 窗口激活策略（多层兜底、微信特化） |
| [permissions.md](references/permissions.md) | 辅助功能权限与安装路径坑 |

## 核心要点速查

- 启动入口 `App/SwitchApp.swift` → `AppDelegate` → `AppEnvironment`（依赖容器）→ `AppLifecycleController` 调度
- 窗口快照：`WindowSnapshotService`（actor，单飞行共享扫描）合并 CGWindowList + AX 窗口
- 激活：`SystemWindowActivator`，AX raise → activate → openApplication → AppleScript 四层兜底
- 构建安装用 `./scripts/run.sh`（固定路径安装，避免权限每次编译失效）
- 代码提交推 Gitea：`git push`（origin 已指向局域网 Gitea）

## 更新日志

| 日期 | 变更 |
|------|------|
| 2026-08-25 | 创建知识库（v1.0.0），收录架构、命令、窗口管线、激活、权限五篇文档 |
