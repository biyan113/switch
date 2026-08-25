# 开发命令

## 构建并安装（推荐）

```bash
cd /Users/pan/Desktop/Mac/Switch
./scripts/run.sh
```

脚本做的事：

1. 有 xcodegen 时重新生成工程
2. `xcodebuild` Debug 构建（Team `534WBL65N6`，derivedData 在项目内 `.derivedData/`）
3. 杀掉旧实例 → `ditto` 覆盖安装到 **`/Applications/Switch.app`**（固定路径）
4. 校验签名并 `open` 启动

> **为什么必须用 run.sh 而不是直接 Xcode 跑**：辅助功能权限绑定可执行文件路径。用固定安装路径 + 稳定开发者签名，权限才不会每次编译都失效。若直接在 Xcode 里 Run，产物在 DerivedData 里路径每次变，授权会丢。

## 手动构建（不安装）

```bash
xcodegen generate
xcodebuild -scheme Switch -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath .derivedData build
```

产物在 `.derivedData/Build/Products/Debug/Switch.app`。

## 清理权限失效的旧条目

授权后辅助功能列表出现多个 Switch 时：

1. 系统设置 → 隐私与安全性 → 辅助功能
2. 删除路径含 `DerivedData` 的旧条目，只保留 `/Applications/Switch.app`
3. 重新开关一次授权

## Git（局域网 Gitea）

```bash
git push            # 推送到 origin/main（git@192.168.1.101:panw3i/switch.git）
git log --oneline   # 查看历史
```

首次提交新改动：`git add -A && git commit -m "..." && git push`。

## 知识库维护

```bash
kb          # 加载索引
kb s <词>   # 搜索知识库
kb u        # 按 git 变更增量更新知识库
```

## 调试

- 日志走 OSLog，subsystem `com.switch.app`，categories：`WindowScan` / `Activation` / `Permission` / `UI` / `Hotkey`

```bash
log stream --predicate 'subsystem == "com.switch.app"'
```
