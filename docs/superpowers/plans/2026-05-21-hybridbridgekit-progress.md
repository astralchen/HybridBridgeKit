# HybridBridgeKit 开发进度任务表

## 说明

本文件参考 Kiro spec-driven development 的 `tasks.md` 做法：任务按可执行单元拆分，使用 checkbox 跟踪完成度，并为每个任务标注状态、依赖、关联需求和验收标准。实现方案本体见 `2026-05-21-hybridbridgekit.md`。

## 状态图例

- `[ ]` 未开始
- `[-]` 进行中
- `[x]` 已完成
- `[!]` 阻塞

## 需求索引

| ID | 需求 | 验收标准 |
| --- | --- | --- |
| R1 | Swift 6 并发安全 | `swift build` 在 Swift 6 语言模式和 strict concurrency 下通过，无未处理并发安全错误。 |
| R2 | iOS 13 兼容 | Package 最低平台为 `.iOS(.v13)`，不依赖 SwiftUI、Combine、第三方库或 iOS 14+ 专属 API。 |
| R3 | Core 消息桥 | 支持 Sendable 消息模型、handler 注册、请求路由、超时、取消和 exactly-once 回调。 |
| R4 | JS bridge | 支持 Promise、callbackId、事件订阅、重复回调保护和非法消息容错。 |
| R5 | WebKit 容器 | 提供 `@MainActor` WebView/Controller，支持 JS 注入、导航控制、cookie、UA、生命周期清理。 |
| R6 | 生产级交付 | 提供 README、DocC、示例 HTML、CI 和完整测试验证。 |

## Spec 工件状态

| 工件 | 状态 | 文件 | 说明 |
| --- | --- | --- | --- |
| Requirements | 已完成 | 本文件的“需求索引” | 当前需求以 R1-R6 形式维护。 |
| Design | 已完成 | `2026-05-21-hybridbridgekit.md` | 记录模块、API、并发安全和生产级要求。 |
| Tasks | 已完成 | 本文件 | 当前任务表采用 Kiro 风格维护。 |

## Tasks

- [x] 0. 建立规格文件
  - 状态：已完成
  - 依赖：无
  - 关联需求：R6
  - 验收标准：计划文件和进度任务表分别独立存在，且进度文件可单独维护。

- [ ] 1. 创建 Swift Package 基础结构
  - 状态：未开始
  - 依赖：0
  - 关联需求：R1, R2
  - 验收标准：存在 `Package.swift`、`Sources/`、`Tests/`；Package 声明 Swift tools 6.0、Swift 6 语言模式、`.iOS(.v13)`。

- [ ] 1.1 配置 Package manifest
  - 状态：未开始
  - 依赖：1
  - 关联需求：R1, R2
  - 验收标准：定义 `HybridBridgeCore`、`HybridBridgeJavaScript`、`HybridBridgeWebKit` 三个 library target 及对应 test target。

- [ ] 1.2 建立源码与测试目录
  - 状态：未开始
  - 依赖：1.1
  - 关联需求：R6
  - 验收标准：目录结构与 target 名称一致，空包可被 SwiftPM 识别。

- [ ] 2. 编写 Core 层失败测试
  - 状态：未开始
  - 依赖：1
  - 关联需求：R1, R3
  - 验收标准：测试覆盖 `JSONValue` 编解码、Sendable 跨任务传递、handler 注册、并发请求、超时和 exactly-once。

- [ ] 3. 实现 `HybridBridgeCore`
  - 状态：未开始
  - 依赖：2
  - 关联需求：R1, R3
  - 验收标准：Core 测试通过；public 类型满足 Sendable 或明确 actor 隔离；并发请求不会串线或重复完成。

- [ ] 3.1 实现 Sendable 消息模型
  - 状态：未开始
  - 依赖：2
  - 关联需求：R1, R3
  - 验收标准：`JSONValue`、`BridgeMessage`、`BridgeRequest`、`BridgeResponse`、`BridgeError` 可编码、可解码、可跨并发边界传递。

- [ ] 3.2 实现 handler registry
  - 状态：未开始
  - 依赖：3.1
  - 关联需求：R1, R3
  - 验收标准：支持 `register`、`registerAsync`、`unregister`；同名覆盖行为确定；并发注册和调用无数据竞争。

- [ ] 3.3 实现 pending request 管理
  - 状态：未开始
  - 依赖：3.1
  - 关联需求：R1, R3
  - 验收标准：成功、失败、超时、取消竞态下只完成一次，完成后清理 pending state。

- [ ] 4. 编写 JavaScript bridge 协议验证
  - 状态：未开始
  - 依赖：1
  - 关联需求：R4
  - 验收标准：验证 Promise、callbackId、事件订阅、重复回调保护和 malformed response 容错。

- [ ] 5. 实现 `HybridBridgeJavaScript`
  - 状态：未开始
  - 依赖：4
  - 关联需求：R4
  - 验收标准：导出内置 bridge JS；网页 API 为 `window.HybridBridge.call` 与 `window.HybridBridge.on`；错误格式统一为 `{ code, message, details }`。

- [ ] 6. 编写 WebKit 层测试
  - 状态：未开始
  - 依赖：1, 3, 5
  - 关联需求：R1, R2, R5
  - 验收标准：测试覆盖导航策略、JS 注入配置、cookie、UA、message handler proxy 释放。

- [ ] 7. 实现 `HybridBridgeWebKit`
  - 状态：未开始
  - 依赖：6
  - 关联需求：R1, R2, R5
  - 验收标准：WebKit 相关类型隔离在 `@MainActor`；WebView 操作只在主 actor 执行；deinit 清理 handler、观察者和 pending callbacks。

- [ ] 7.1 实现 `HybridBridgeConfiguration`
  - 状态：未开始
  - 依赖：6
  - 关联需求：R1, R2, R5
  - 验收标准：配置类型满足 Sendable，支持 allowed hosts、blocked schemes、timeout、debug logging、auto inject JS、custom UA、cookies、extra scripts。

- [ ] 7.2 实现 WebView 和 ViewController
  - 状态：未开始
  - 依赖：7.1
  - 关联需求：R5
  - 验收标准：提供 `HybridBridgeWebView` 和 `HybridBridgeViewController`，能注册 handler、调用 JS、emit 事件、处理加载状态。

- [ ] 8. 添加文档与示例
  - 状态：未开始
  - 依赖：3, 5, 7
  - 关联需求：R6
  - 验收标准：`README.md`、DocC 文档和最小 HTML 示例覆盖安装、Swift/H5 调用、并发安全和安全配置。

- [ ] 9. 添加 CI
  - 状态：未开始
  - 依赖：8
  - 关联需求：R6
  - 验收标准：CI 在 macOS 环境执行 `swift build` 与 `swift test`。

- [ ] 10. 执行最终验证
  - 状态：未开始
  - 依赖：9
  - 关联需求：R1, R2, R3, R4, R5, R6
  - 验收标准：`swift build` 和 `swift test` 通过；如本机支持，追加 iOS Simulator `xcodebuild` 构建验证。

## 追加进度记录

| 日期 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| 2026-05-21 | Public API handler 覆盖日志 | 已完成 | `BridgeRouter.register`/`registerAsync` 返回覆盖状态；`HybridBridgeWebView` 在 debug 模式记录 `handlerOverridden`。 |
| 2026-05-21 | Public API 文档同步 | 已完成 | README、DocC、Kiro 需求、设计和任务文档已同步同名 handler 覆盖行为。 |
| 2026-05-21 | 生产级可观测性与格式错误响应 | 已完成 | 增加注册、调用、响应、超时、取消日志事件；格式错误但带 `id` 的消息返回 `invalidMessage`；取消错误携带具体 request id。 |
| 2026-05-21 | 安全策略模型与错误码 | 已完成 | 完成 Kiro 任务 21、22：页面信任策略、handler policy、rate limit policy、nonce 模式、请求上下文和安全错误码；Core 定向测试通过。 |
| 2026-05-21 | 方法名与 payload 限制 | 已完成 | 完成 Kiro 任务 23、24：方法名校验、JSON 编码字节大小计算、WebKit 配置字段、请求参数和响应结果大小拒绝；WebKit 定向测试通过。 |
| 2026-05-21 | Handler 级安全策略注册 | 已完成 | 完成 Kiro 任务 25、26：Core 路由保存 handler policy，支持 dispatch 前策略拒绝；WebKit 增加带 policy 注册和敏感 handler 便捷注册；全量 `swift test` 50 项通过。 |
| 2026-05-21 | 请求上下文、session、nonce、rate limit 与安全日志 | 已完成 | 完成 Kiro 任务 27-39：请求上下文注入、page session 轮换、nonce 安全 envelope、用户手势字段、rate limit actor、安全拒绝日志和 JS 协议更新。 |
| 2026-05-21 | 安全文档、示例和最终验证 | 已完成 | 完成 Kiro 任务 40：README、DocC、最小 HTML 和独立示例 App 已同步；`swift build`、`swift test`、SPM iOS Simulator 构建和示例 App 构建均通过。 |
| 2026-05-21 | 示例交付形态固化 | 已完成 | 完成 Kiro 任务 41：新增测试 fixture HTML，并通过测试校验 README、fixture 和 HTML 示例共同覆盖公开网页协议。 |
