# Switch

macOS 桌面窗口切换器。屏幕上一个可自由拖动的圆点浮标,点击列出所有已打开窗口,再点即切换。

## 特性

- **圆点浮标**:任意屏幕任意位置自由拖动,带窗口数角标,位置自动记忆
- **窗口列表**:按应用分组,图标 + 标题,最小化/当前状态一目了然
- **条目操作**:
  - 隐藏/显示切换:最小化窗口或还原(乐观更新,点击即时生效无闪烁)
  - 关闭:直接关闭窗口
  - 右键条目:「从列表隐藏」——该应用永久从列表消失,设置中可恢复
- **激活兜底**:对微信等顽固应用多层激活(NSRunningApplication → openApplication → AppleScript)
- **权限降级**:无辅助功能权限时仍可列出窗口、切换应用本体
- **自定义**:菜单栏图标、圆点大小/透明度、按钮显隐、忽略列表管理

## 安装

需要 macOS 14+ 与 Xcode 16+:

```bash
git clone https://github.com/biyan113/switch.git
cd switch
./scripts/run.sh
```

脚本自动完成:生成 Xcode 工程 → 构建 → 安装到 `/Applications/Switch.app` → 启动。

> 务必用 `run.sh` 安装:辅助功能权限绑定可执行文件路径,固定安装路径 + 稳定签名才能保证授权不随重新编译失效。

## 首次使用

1. 系统设置 → 隐私与安全性 → 辅助功能 → 勾选 Switch
2. 拖动圆点到任意位置
3. 点击圆点展开窗口列表,点击某一窗口切换过去

## 使用

| 操作 | 说明 |
|------|------|
| 左键点击圆点 | 打开/关闭窗口列表 |
| 拖动圆点 | 移动到任意位置(自动记住) |
| 右键圆点 | 菜单:显示全部窗口 / 隐藏圆点 / 权限 / 设置 / 退出 |
| 点击条目 | 切换到该窗口 |
| 条目 ▬ / ↑ | 最小化(隐藏)窗口 / 还原已最小化的窗口 |
| 条目 ✕ | 关闭窗口 |
| 右键条目 | 从列表隐藏该应用(永久忽略,设置中可恢复) |
| 菜单栏图标 | 开关圆点 / 权限 / 设置 / 退出 |

## 设置

- **圆点浮标**:启动时显示、大小、不透明度
- **窗口列表**:点击外部关闭列表、全屏时显示圆点
- **条目操作**:关闭 / 隐藏按钮显隐
- **已隐藏的应用**:恢复被忽略的应用

## 开发

- Swift 6(`SWIFT_STRICT_CONCURRENCY: complete`)/ SwiftUI + AppKit,macOS 14+,XcodeGen 生成工程
- `project.yml` 是工程真相源,`*.xcodeproj` / `.derivedData` 不提交
- 分层结构:`App`(生命周期)/ `Domain`(模型与规则)/ `Infrastructure`(窗口采集、激活、权限)/ `Presentation`(UI)/ `Services`(状态栏、图标缓存)
- 窗口采集:CGWindowList + AX 双通道,`WindowMatcher` 按标题/位置合并,`WindowFilter` 过滤系统辅助进程
- 激活:AX raise → activate → openApplication → AppleScript 多层兜底(微信特化)
- 刷新:按原因防抖(事件 900ms / 工作区 600ms)+ 30s 定时,快照用 `stableContentKey` 对比避免无谓重建

## License

[MIT](LICENSE)
