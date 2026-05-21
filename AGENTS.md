# AGENTS.md

## 沟通规则

- 必须始终使用中文回答。
- 所有代码解释、分析、注释必须使用中文。
- 除非用户明确要求，否则禁止使用英文。
- Swift 类型名、API 名、文件名、命令、协议字段名可以保留英文原文。

## 项目目标

本项目要实现 `HybridBridgeKit`：一个兼容 iOS 13、基于 Swift 6、零第三方依赖、符合 Swift strict concurrency 要求的网页与原生交互 Swift Package。

核心能力：

- 基于 `WKWebView` 的 Web 容器。
- JavaScript 与原生 Swift 双向通信。
- Promise 和 callback 双协议兼容。
- 闭包 handler 和 async/await handler 双 API。
- Swift 6 并发安全、`Sendable` 约束和 `@MainActor` WebKit 边界。

## Kiro 规格文件

本项目采用 Kiro 风格的三件套规格文件：

- 需求：`.kiro/specs/hybridbridgekit/requirements.md`
- 设计：`.kiro/specs/hybridbridgekit/design.md`
- 任务：`.kiro/specs/hybridbridgekit/tasks.md`

实现前必须先阅读这三份文件，并按 `tasks.md` 的任务顺序推进。完成任务后，必须同步更新 `tasks.md` 中对应 checkbox 状态。

## 实现约束

- `Package.swift` 必须使用 Swift tools 6.0。
- Package 最低平台必须为 `.iOS(.v13)`。
- 不允许引入第三方依赖。
- 不允许依赖 SwiftUI、Combine 或 iOS 14+ 专属 API。
- WebKit 和 UIKit 相关类型必须隔离在 `@MainActor`。
- 跨并发边界的 public 值类型必须满足 `Sendable`，或明确由 actor/main actor 隔离。
- Core 层不得使用 `Any` 表示消息 payload，应使用 `JSONValue: Sendable`。
- handler 闭包必须声明为 `@Sendable`。
- 所有 pending request 必须保证 exactly-once 完成语义。

## 测试与验证

开发必须优先补测试，再实现功能。每个核心行为至少覆盖：

- `JSONValue` 编解码。
- `Sendable` 跨任务传递。
- handler 注册、覆盖、移除和分发。
- 并发请求响应不串线。
- 超时、取消、成功响应竞态下只完成一次。
- JavaScript Promise、callback 和事件协议。
- WebKit 配置、导航策略、脚本注入和生命周期清理。

完成阶段性实现后必须运行：

```bash
swift build
swift test
```

如果本机具备 iOS Simulator 构建能力，再追加 `xcodebuild` 验证。

## 文档要求

交付时必须包含：

- `README.md`：安装、快速开始、Swift 示例、JavaScript 示例、并发安全说明、安全配置建议。
- DocC 文档：public API、错误码、线程模型、`Sendable` 约束和网页协议。
- 最小 HTML 示例：网页调原生、原生调网页、事件广播和并发调用。

## 文件编辑规则

- 优先保持改动小而聚焦。
- 不要删除用户已有内容，除非用户明确要求。
- 不要重置或回滚非本人改动。
- 修改代码后必须根据实际进度更新 `.kiro/specs/hybridbridgekit/tasks.md`。
