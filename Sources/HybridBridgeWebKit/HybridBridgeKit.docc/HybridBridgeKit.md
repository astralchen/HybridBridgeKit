# ``HybridBridgeWebKit``

HybridBridgeKit 提供 Swift 6 并发安全的网页与原生交互能力。

## 主题

### 配置

- ``HybridBridgeConfiguration``
- ``HybridBridgeCookie``
- ``HybridBridgeUserScript``
- ``NavigationPolicyEvaluator``
- ``HybridBridgeLoadingState``
- ``HybridBridgeLogger``
- ``HybridBridgeLogEvent``

### WebKit 容器

- ``HybridBridgeWebView``
- ``HybridBridgeViewController``
- ``WeakScriptMessageHandler``

### 核心类型说明

`JSONValue` 是所有 bridge payload 的唯一公开 JSON 表示，用于替代 `Any`，支持 string、number、bool、array、object 和 null，并满足 `Sendable` 与 `Codable`。

`BridgeRequest` 表示网页或原生发起的一次调用，核心字段包括 `id`、`method`、`params`、`callbackId`、`sessionId`、`nonce` 和 `userGesture`。`BridgeResponse` 表示响应，使用同一 `id` 与请求独立匹配，并通过 `result` 或 `error` 表示最终结果。

`BridgeMessage` 是请求和响应的统一封装。`BridgeError` 是统一错误结构，所有错误都编码为 `{ code, message, details }`。`BridgeRouter` 负责 handler 注册、覆盖、移除和调用路由；`BridgeCallbackManager` 负责 native-to-web request id、pending callback、超时、取消和 exactly-once 完成。

`HybridBridgeConfiguration` 是 WebKit 层配置入口，包含 allowed hosts、blocked schemes、custom user agent、cookies、timeout、debug logging、auto inject JS、extra user scripts、页面信任策略、handler 默认策略、消息大小限制、方法名规则和 nonce 模式。

### 线程模型

WebKit 和 UIKit 相关类型隔离在 `@MainActor`。`HybridBridgeWebView` 管理 `WKWebView`、`WKUserContentController`、`WKScriptMessageHandler`、navigation delegate 和 UI delegate，所有相关操作都在主 actor 上执行。Core 层使用 `Sendable` 值类型和 actor 保护共享状态，避免数据竞争。

Core 层的消息协议由 `BridgeRequest`、`BridgeResponse` 和 `BridgeMessage` 表示。handler registry、request id 生成器和 pending callback 存储均使用 actor 隔离。`PendingRequestStore` 支持完成、取消、取消全部和超时控制；`BridgeCallbackManager` 负责创建请求、挂起回调，并按响应 id 完成对应 pending request。handler 注册或移除与请求进入并发发生时，请求开始后使用已捕获的 handler 快照。

### WebKit 生命周期

`HybridBridgeWebView` 会自动注入内置 JavaScript，写入配置中的 cookie，设置自定义 UA，执行导航 allowlist/denylist 判断，并通过 `loadingState` 暴露加载状态。自动注入脚本由 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)` 生成，并使用 `HybridBridgeConfiguration.timeout`。页面开始导航时，未完成的 native-to-web request 会统一失败为 `navigationInterrupted`；WebView 释放时会失败为 `webViewUnavailable`，并移除 script message handler 和 user scripts。`WeakScriptMessageHandler` 只弱持有真实 delegate，用于避免 `WKUserContentController` 强引用容器造成循环引用。

### 调试日志

`HybridBridgeLogger` 默认关闭。开启后只记录 handler 注册/覆盖/移除、method、request id、调用开始、响应接收、超时、取消、导航 URL、加载状态、晚到响应、pending 批量取消、cookie 名称和生命周期事件，不输出完整 payload、cookie value 或敏感业务参数。

格式错误消息会记录为 `invalidMessage`。如果消息体仍可提取请求 `id`，WebKit 层会通过固定 bridge 方法返回同一 `id` 的结构化 `invalidMessage` 响应，便于网页侧按原请求完成失败分支。

### 安全策略

`HybridBridgeConfiguration` 支持默认页面信任策略、默认 handler 策略、消息大小限制、方法名规则、保留前缀和 nonce 模式。`HybridBridgeWebView` 在业务 handler 执行前会校验方法名、payload 大小、页面 session、nonce、页面信任、用户手势和 rate limit。

敏感接口可以使用 `registerSensitive` 或 `registerSensitiveAsync` 注册。敏感策略默认要求可信页面、nonce、较小 payload 限制和脱敏日志。普通 handler 可以通过 `register(name:policy:handler:)` 或 `registerAsync(name:policy:handler:)` 指定 `HybridBridgeHandlerPolicy`。

每次主 frame 导航开始时，WebKit 层会轮换 `pageSessionID` 和 `pageNonce`；页面完成加载后会调用固定 JS 入口 `window.__HybridBridgeConfigureSecurity`，让 H5 后续请求携带 session 和 nonce。旧 session 的迟到响应会被拒绝为 `sessionExpired`，nonce 缺失或不匹配会返回 `invalidNonce`。

### 错误协议

网页与原生都使用 `{ code, message, details }` 错误结构。常见错误码包括：

- `invalidMessage`
- `handlerNotFound`
- `handlerFailed`
- `requestTimedOut`
- `requestCancelled`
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

### 网页协议

网页侧通过 `window.HybridBridge.call(name, params)` 发起 Promise 调用，也可以通过 `window.HybridBridge.call(name, params, callback)` 使用 callback 兼容模式。callback 模式会携带 `callbackId`。原生事件通过 `window.HybridBridge.on(event, handler)` 订阅。网页可通过 `window.HybridBridge.register(name, handler)` 注册 native-to-web RPC handler，原生 `callJavaScript(method:params:)` 会按 request id 等待网页响应。`HybridBridgeJavaScript.source` 可直接导出给 H5 手动引入；自定义超时可使用 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)` 生成，协议与 WebKit 自动注入保持一致。

安全 envelope 会携带 `protocolVersion`、`sessionId`、`nonce` 和 `userGesture`。H5 手动引入脚本时仍应使用同一份 `HybridBridgeJavaScript.source`，避免协议字段与原生自动注入不一致。
