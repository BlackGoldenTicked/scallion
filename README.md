# Scallion 🧅

> 一款极简、原生、为 macOS 打造的 Spotlight / Raycast 替代品。使用 Swift + SwiftUI 编写，零依赖，开箱即用。

**Scallion** 是一个轻量级的 macOS 启动器，按下 `⌥ Space` 即可在屏幕中央唤出浮动面板，让你像专业开发者一样用键盘掌控一切：搜索应用、粘贴历史剪贴板、触发快捷操作。

---

## ✨ 主要功能

### 🚀 极速应用启动器
- 全局热键 **`⌥ Space`** 一键唤出，屏幕居中浮动面板
- 自动索引 `/Applications`、`/System/Applications`、`~/Applications` 下的全部应用
- 智能模糊匹配 + 基于「使用频次 × 最近使用时间」的排序算法
- 留空输入即可看到最常用的应用，按 `↩︎` 立刻启动

### 📋 无限剪贴板历史
- 自动记录文本与图片，无数量上限
- 持久化保存于 `~/Library/Application Support/Scallion`
- 全局热键 **`⌘ ⇧ H`** 随处直达剪贴板历史（再按一次即收起）
- 通过 Accessibility API 模拟 `⌘V`，粘贴到任意目标应用

### ⚡ 动作面板（Action Panel）
- 任意项目上按 `⌘ K` 打开动作面板
- 支持 **`⌘1` … `⌘9`** 数字键一键触发对应动作
- 上下文相关：不同类型的条目展示不同的可执行动作

### 🎨 原生体验
- 100% SwiftUI，无 Electron、无 WebView
- 占用极小，启动毫秒级
- 符合 macOS 视觉规范的浮动面板与暗色主题

---

## ⌨️ 快捷键

| 操作 | 快捷键 |
|---|---|
| 唤出 / 关闭 Scallion | `⌥ Space` |
| 跳转剪贴板历史（全局）| `⌘ ⇧ H` |
| 列表上下移动 | `↑` `↓` |
| 激活当前条目 | `↩︎` |
| 打开动作面板 | `⌘ K` |
| 触发第 N 个动作 | `⌘ 1` … `⌘ 9` |
| 返回 / 关闭 | `⎋` |

> 默认行为是**应用启动器**：留空输入则按使用习惯排序展示应用列表。输入任意关键词时，也会匹配内置 `clipboard` 命令。

---

## 🛠 编译与运行

```bash
git clone https://github.com/BlackGoldenTicked/scallion.git
cd scallion
./scripts/build.sh
open Scallion.app
```

**环境要求：**
- macOS 14（Sonoma）或更高版本
- Swift 5.9+（建议 Xcode 15 或更新版本）

---

## 🔐 权限说明

首次使用「粘贴剪贴板历史」功能时，macOS 会请求 **Accessibility（辅助功能）** 权限——这是合成 `⌘V` 按键事件所必需的。请前往：

> *系统设置 → 隐私与安全性 → 辅助功能* 中授权 Scallion。

Scallion 不联网、不收集任何数据，所有历史记录仅保存在本地。

---

## 📂 项目结构

```
Sources/Scallion/
├── App/              入口、AppDelegate、主面板窗口、全局热键
│   ├── Entry.swift
│   ├── AppDelegate.swift
│   ├── MainPanel.swift
│   └── HotKey.swift
├── Core/             路由、命令、模糊匹配、动作、使用统计
│   ├── AppRouter.swift
│   ├── Command.swift
│   ├── Fuzzy.swift
│   ├── Action.swift
│   └── Usage.swift
├── UI/               SwiftUI 视图层
│   ├── RootView.swift
│   ├── SearchBar.swift
│   ├── ResultList.swift
│   ├── ActionPanel.swift
│   ├── FooterBar.swift
│   ├── KeyHandler.swift
│   └── Theme.swift
└── Features/
    ├── AppLauncher/  AppIndex（应用索引）
    └── Clipboard/    ClipboardStore + ClipboardView
```

---

## 🤝 贡献

欢迎提交 Issue 与 PR。Scallion 的设计目标是「**少即是多**」——优先保留通用、高频、键盘可达的功能，谨慎引入复杂度。

## 📄 许可证

MIT License
