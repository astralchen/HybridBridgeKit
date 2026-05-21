# HybridBridgeKit：生产级 iOS 13 Swift Web/Native Bridge

## 当前状态

`HybridBridgeKit` 已完成第一版实现。它是一个 Swift 6 语言模式、最低 iOS 13、零第三方依赖的 Swift Package，基于 `WKWebView` 提供网页与原生交互能力，并按 Swift 6 strict concurrency 要求组织类型、闭包和 WebKit 主线程边界。

当前交付包含：

- Swift Package：`HybridBridgeCore`、`HybridBridgeJavaScript`、`HybridBridgeWebKit`。
- 聚合 product：`HybridBridgeKit`。
- README、DocC、Kiro requirements/design/tasks。
- 最小 HTML 示例、测试 fixture HTML、独立 UIKit 示例 App。
- macOS CI workflow。
- 单元测试覆盖 Core、JavaScript、WebKit 和安全策略。

## 实现目标

- 兼容 iOS 13。
- 使用 Swift tools 6.0 和 Swift 6 语言模式。
- 不依赖 SwiftUI、Combine、Objective-C API 或第三方库。
- 支持 H5 调原生：Promise 与 callback 双协议。
- 支持原生调 H5：事件广播与 request id 独立匹配的 RPC。
- 支持闭包 handler 与 async/await handler。
- 支持生产级安全校验：来源信任、方法名、payload 大小、session、nonce、rate limit、用户手势和敏感 handler 策略。
- 所有 pending request 使用 exactly-once 完成语义。

## 模块设计

### HybridBridgeCore

Core 层不依赖 WebKit 或 UIKit，负责消息协议、错误结构、handler 路由和 pending request 管理。

核心类型：

- `JSONValue: Sendable, Codable, Equatable`：替代 `Any` 的 JSON payload 表示。
- `BridgeRequest: Sendable, Codable, Equatable`：请求协议，包含 `id`、`method`、`params`、`callbackId`、`sessionId`、`nonce` 和 `userGesture`。
- `BridgeResponse: Sendable, Codable, Equatable`：响应协议，包含 `id`、`result`、`error`、`sessionId` 和 `nonce`。
- `BridgeMessage: Sendable, Codable, Equatable`：统一包装 request 与 response。
- `BridgeError: Error, Sendable, Codable, Equatable`：统一错误结构 `{ code, message, details }`。
- `BridgeRouter`：并发安全的 handler 注册、覆盖、移除和调用路由。
- `BridgeCallbackManager`：request id 生成、pending callback、超时、取消和 exactly-once 管理。
- `HybridBridgePageTrustPolicy`：页面信任策略。
- `HybridBridgeHandlerPolicy`：handler 级安全策略。
- `HybridBridgeRateLimitPolicy` 与 `HybridBridgeRateLimiter`：限流配置与 actor 实现。
- `BridgeRequestContext`：handler 上下文，包含 URL、origin、主 frame、page session、信任状态、用户手势和 nonce 状态。

并发边界：

- public 数据模型显式满足 `Sendable`。
- handler 闭包统一为 `@Sendable`。
- handler registry、request id 和 pending request 使用 actor 隔离。
- handler 注册/移除与请求进入并发发生时，请求开始时捕获当前 handler 快照。

### HybridBridgeJavaScript

JavaScript 模块导出内置 `window.HybridBridge` 脚本。`HybridBridgeJavaScript.source` 和 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)` 使用同一源码生成器，保证 H5 手动引入与 WebKit 自动注入协议一致。

网页 API：

- `window.HybridBridge.call(name, params)`：返回 Promise。
- `window.HybridBridge.call(name, params, callback)`：callback 兼容模式。
- `window.HybridBridge.on(event, handler)`：监听原生事件。
- `window.HybridBridge.register(name, handler)`：注册可被原生调用的网页 handler。
- `window.__HybridBridgeReceiveResponse(response)`：固定响应入口。
- `window.__HybridBridgeEmitEvent(event, payload)`：固定事件入口。
- `window.__HybridBridgeCallFromNative(request)`：固定 native-to-web RPC 入口。
- `window.__HybridBridgeConfigureSecurity(configuration)`：注入 page session 与 nonce。

安全与稳定性：

- 不执行消息体中的动态 JavaScript。
- 每个 pending request 按 `id` 匹配响应。
- Promise/callback 完成后立即删除 pending，重复响应被忽略。
- malformed response、重复响应、旧 session 响应和 nonce 错误响应都有保护。

### HybridBridgeWebKit

WebKit 层提供 `@MainActor` 的 `HybridBridgeWebView` 和 `HybridBridgeViewController`，所有 `WKWebView`、`WKUserContentController`、navigation delegate、UI delegate 和 message handler 操作都约束在主 actor。

主要能力：

- 自动注入内置 JS bridge。
- 管理 `WKUserContentController` 和弱引用 `WKScriptMessageHandler` proxy。
- 导航 allowlist/denylist。
- cookie 写入。
- custom user agent。
- 加载状态 `HybridBridgeLoadingState`。
- debug logger，默认静默。
- 页面 session 与 nonce 生命周期。
- WebView 释放、页面导航、Web content process terminate 时清理 pending request、超时任务和临时状态。

## Public API

### 配置入口

`HybridBridgeConfiguration: Sendable, Equatable` 支持：

- `allowedHosts`
- `blockedSchemes`
- `timeout`
- `debugLoggingEnabled`
- `autoInjectJavaScript`
- `customUserAgent`
- `cookies`
- `extraUserScripts`
- `allowsFileURLs`
- `defaultTrustPolicy`
- `defaultHandlerPolicy`
- `maxMessageBytes`
- `allowedMethodPattern`
- `reservedMethodPrefixes`
- `nonceMode`

### 原生注册

- `register(name:handler:)`
- `registerAsync(name:handler:)`
- `register(name:policy:handler:)`
- `registerAsync(name:policy:handler:)`
- `registerSensitive(name:trustPolicy:handler:)`
- `registerSensitiveAsync(name:trustPolicy:handler:)`
- `unregister(name:)`

同名 handler 重复注册时默认覆盖；开启 debug 后输出脱敏的覆盖日志。

### 原生调用网页

- `callJavaScript(method:params:completion:)`
- `callJavaScript(method:params:) async throws -> JSONValue`
- `emit(event:payload:)`

`callJavaScript` 每次调用创建独立 request id，并按同一 id 等待网页 `BridgeResponse`。成功、失败、超时、取消、页面跳转、WebView 释放和 JS 执行失败之间只会产生一个最终结果。

## 安全策略

默认安全行为：

- 默认阻止 `javascript:`、`data:` 等危险 scheme。
- 默认不允许 file URL；本地示例需显式开启 `allowsFileURLs`。
- 生产网络页面需显式配置 `allowedHosts` 或 `HybridBridgePageTrustPolicy`。
- 未授权 host、未知 scheme、格式错误消息、非法方法名、超大 payload、重复响应和旧 session 响应都会被拒绝或忽略。
- 原生不会执行来自消息体的动态 JS，只调用固定 bridge 方法。

可配置安全 API：

- `HybridBridgePageTrustPolicy` 支持 scheme、精确 host、host 后缀、path 前缀、localhost 和 file URL。
- `HybridBridgeHandlerPolicy` 支持可信页面、payload 限制、响应限制、用户手势、rate limit、nonce 和敏感标记。
- `HybridBridgeNonceMode` 支持关闭、全量开启、敏感 handler 必需。
- `HybridBridgeMethodValidator` 限制 bridge method 字符集和长度。
- `HybridBridgePayloadSizer` 使用 JSON 编码字节数计算 payload 大小。
- `HybridBridgeLogger` 默认静默，debug 开启后只记录 method、id、错误 code、字节数、脱敏 URL 和状态，不输出完整 payload、token、cookie value 或 Authorization header。

敏感接口建议：

- token、用户资料、支付等接口使用 `registerSensitive` 或 `registerSensitiveAsync`。
- 优先让原生代理请求后端，不建议把真实 token 直接返回给 H5。
- 必要时组合 host/path trust policy、nonce、payload 限制、rate limit 和 CSP。

## 并发安全模型

- Package 使用 Swift 6 语言模式。
- SwiftPM 开启 `StrictConcurrency` upcoming feature。
- Core 层 public 数据模型满足 `Sendable`。
- handler closure 标记为 `@Sendable`。
- handler registry、pending callbacks、request id、rate limit 状态由 actor 隔离。
- WebKit 类型隔离在 `@MainActor`。
- WebKit 回调和 JS evaluation 都回到主 actor。
- pending request 采用 exactly-once gate，超时、取消、成功、失败、导航中断和释放竞态只允许一个最终结果。

## 错误码

当前稳定错误码包括：

- `invalidMessage`
- `handlerNotFound`
- `handlerFailed`
- `requestTimedOut`
- `requestCancelled`
- `duplicateCompletion`
- `webViewUnavailable`
- `navigationInterrupted`
- `navigationBlocked`
- `javaScriptEvaluationFailed`
- `payloadTooLarge`
- `invalidMethod`
- `untrustedPage`
- `rateLimited`
- `invalidNonce`
- `sessionExpired`
- `userGestureRequired`
- `policyRejected`

所有 Swift 与 JavaScript 错误均使用 `{ code, message, details }`。

## 文档与示例交付

已提供：

- `README.md`：安装方式、30 秒快速接入、Swift handler、H5 Promise/callback、并发安全、安全配置建议、token 获取建议、CSP 建议。
- `Sources/HybridBridgeWebKit/HybridBridgeKit.docc/HybridBridgeKit.md`：核心类型、错误码、Web API 协议、线程模型和并发保证。
- `Examples/MinimalHTML/index.html`：最小 HTML 示例，覆盖 H5 调 native、native-to-web handler、native 广播事件、并发批量调用和敏感接口示例。
- `Tests/HybridBridgeJavaScriptTests/Fixtures/bridge-example.html`：测试 fixture，随 `swift test` 校验公开网页协议示例不漂移。
- `Examples/HybridBridgeExampleApp/`：独立 UIKit 示例 App，使用本地 Swift Package 依赖。

## 测试覆盖

已覆盖：

- `JSONValue` 编解码和 `Sendable` 跨任务传递。
- request/response/message 解码。
- closure handler 与 async handler 注册分发。
- 同名 handler 覆盖、移除和并发快照。
- 1000 个并发请求响应按 id 匹配。
- 超时、取消、成功响应竞态 exactly-once。
- Promise、callback、事件、native-to-web RPC JS 协议。
- malformed response、重复响应和 late response 保护。
- 导航 allowlist/denylist。
- cookie、custom UA、JS 注入配置。
- 弱引用 message handler proxy。
- 页面信任、handler policy、payload 限制、方法名限制。
- page session、nonce、rate limit、用户手势、敏感 handler。
- debug 日志脱敏。
- README/fixture/HTML 示例协议覆盖。

## 验证结果

最近验证：

- `swift build`：通过。
- `swift test`：58 个测试通过。

此前已验证：

- `xcodebuild -workspace .swiftpm/xcode/package.xcworkspace -scheme HybridBridgeKit -destination generic/platform=iOS\ Simulator build`：通过。
- `xcodebuild -project Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj -scheme HybridBridgeExampleApp -destination generic/platform=iOS\ Simulator build`：通过。

## 需求追踪

| 需求 | 当前覆盖 |
| --- | --- |
| R1 Swift 6 并发安全 | Sendable 模型、@Sendable handler、actor 隔离、@MainActor WebKit、strict concurrency 构建通过 |
| R2 iOS 13 兼容 | `.iOS(.v13)`，无 SwiftUI/Combine/第三方依赖/iOS 14+ 专属 API |
| R3 Core 消息桥 | request/response/message、handler registry、pending、超时、取消、exactly-once |
| R4 JS bridge | Promise、callbackId、事件、native-to-web RPC、重复响应保护、固定入口 |
| R5 WebKit 容器 | `HybridBridgeWebView`、`HybridBridgeViewController`、JS 注入、导航、cookie、UA、加载状态、生命周期清理 |
| R6 文档与验证 | README、DocC、HTML 示例、测试 fixture、CI、构建和测试验证 |
| R7 独立示例 App | UIKit 示例 App、本地 HTML、本地 SPM 依赖、原生 handler、事件广播、xcodebuild 验证 |
| R8 安全检验 API | trust policy、handler policy、payload、method、session、nonce、rate limit、用户手势、敏感 handler、日志脱敏 |

## 第一版边界

- 不提供 Objective-C API。
- 不提供 SwiftUI 封装。
- 不内置业务鉴权系统。
- 不把真实 token 示例化返回给 H5。
- 用户手势字段是协议级约束；iOS 13 的 WebKit 侧无法完整证明所有网页手势来源。
