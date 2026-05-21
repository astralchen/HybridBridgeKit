# 需求：HybridBridgeKit

## 简介

HybridBridgeKit 是一个面向 iOS 混合应用的 Swift Package。它基于 `WKWebView`，提供生产级、符合 Swift 6 并发安全要求的网页与原生交互能力，同时保持 iOS 13 兼容，并且不引入第三方依赖。

## 需求

### 需求 1：Swift 6 并发安全

**用户故事：** 作为 iOS 框架维护者，我希望包能在 Swift 6 严格并发检查下干净编译，以便使用方可以在现代 Swift 项目中集成，而不需要压制并发安全诊断。

#### 验收标准

1. 当包以 Swift 6 语言模式构建时，系统应在没有未处理严格并发错误的情况下完成编译。
2. 当 public 值跨越并发边界时，系统应将其声明为 `Sendable`，或将其隔离在 `@MainActor` 中。
3. 当 Core 层表示消息载荷时，系统应使用 `JSONValue: Sendable` 模型，而不是使用 `Any`。
4. 当注册 handler 闭包时，系统应要求闭包类型为 `@Sendable`。
5. 当访问 WebKit 对象时，系统应在主 actor 上执行这些操作。

### 需求 2：兼容 iOS 13 且零第三方依赖

**用户故事：** 作为需要支持旧设备的 App 团队，我希望桥接包支持 iOS 13 且没有第三方依赖，以便能被保守的生产项目稳定采用。

#### 验收标准

1. 当 Package manifest 被解析时，系统应声明最低 iOS 平台为 `.iOS(.v13)`。
2. 当包被构建时，系统不应依赖 SwiftUI、Combine 或 iOS 14+ 专属 API。
3. 当解析依赖时，系统不应拉取任何第三方 Package。
4. 当使用方通过 SwiftPM 集成时，系统应暴露稳定的 Core、JavaScript 和 WebKit library product。

### 需求 3：Core 原生桥接路由

**用户故事：** 作为原生 iOS 开发者，我希望拥有并发安全的网页请求路由层，以便 JavaScript 可以可靠调用原生 Swift handler。

#### 验收标准

1. 当 JavaScript 发送合法桥接请求时，系统应将其解码为 `BridgeRequest`。
2. 当已注册的闭包 handler 收到请求时，系统应返回 `JSONValue` 结果或结构化 `BridgeError`。
3. 当已注册的 async handler 收到请求时，系统应等待执行结果，并通过同一响应协议返回。
4. 当请求的方法没有对应 handler 时，系统应返回 `handlerNotFound` 错误。
5. 当多个请求并发执行时，系统应将每个响应路由到匹配的请求 id。
6. 当同一请求的成功、失败、超时、取消或销毁逻辑发生竞态时，系统应确保该请求只完成一次。
7. 当同名 handler 重复注册时，系统应使用新 handler 覆盖旧 handler；开启 debug 日志时，应记录脱敏的覆盖日志。

### 需求 4：JavaScript 桥接 API

**用户故事：** 作为网页开发者，我希望浏览器侧 API 同时支持 Promise 和 callback 风格，以便现代 H5 页面和旧 H5 页面都能使用同一套原生桥。

#### 验收标准

1. 当调用 `window.HybridBridge.call(name, params)` 时，系统应返回 Promise。
2. 当调用 `window.HybridBridge.call(name, params, callback)` 时，系统应通过 callback 返回原生响应。
3. 当原生代码发送事件时，系统应将事件派发给通过 `window.HybridBridge.on(event, handler)` 注册的 handler。
4. 当原生响应格式异常时，系统应安全地 reject 或忽略该响应，不应抛出未捕获的 JavaScript 异常。
5. 当已完成请求收到重复响应时，系统应忽略该响应。

### 需求 5：WebKit 容器

**用户故事：** 作为 App 集成方，我希望获得一个可直接使用的 WebKit 容器，以便无需重复编写 WKWebView 初始化代码，就能嵌入网页内容和原生桥接能力。

#### 验收标准

1. 当 App 创建 `HybridBridgeWebView` 或 `HybridBridgeViewController` 时，系统应配置 JavaScript 注入、消息处理、导航策略、加载状态、cookie 和 user agent 支持。
2. 当 `autoInjectJavaScript` 开启时，系统应通过 `WKUserScript` 注入内置 bridge 脚本。
3. 当导航目标是未授权 host 或被阻止 scheme 时，系统应取消导航。
4. 当 WebKit 容器释放时，系统应移除 script message handler、观察者、超时任务和 pending callback。
5. 当原生代码调用 JavaScript 时，系统应只调用固定 bridge API，不应执行来自消息载荷的动态代码。
6. 当收到格式错误但可提取 `id` 的 bridge 消息时，系统应返回同一 `id` 的 `invalidMessage` 结构化错误。
7. 当 debug 日志开启时，系统应记录注册、调用、响应、超时、取消和导航拒绝，并且不打印完整敏感 payload。

### 需求 6：生产级文档与验证

**用户故事：** 作为生产项目接入方，我希望有文档、示例和自动化验证，以便在集成前能信任包的行为。

#### 验收标准

1. 当开发者打开仓库时，系统应提供 README，内容包含安装方式、快速开始、Swift 示例、JavaScript 示例、并发安全保证和安全配置建议。
2. 当开发者阅读 API 文档时，系统应说明 public 类型、错误码、线程模型、Sendable 约束和网页协议。
3. 当开发者需要示例时，系统应同时在 README、测试 fixture 和 HTML 示例文件中提供协议示例，覆盖网页调原生、原生调网页、事件广播、敏感接口和并发调用。
4. 当 CI 运行时，系统应在 macOS 上执行 `swift build` 和 `swift test`。
5. 当本地 simulator 工具可用时，系统应支持额外的 iOS Simulator 构建验证路径。

### 需求 7：独立示例 App

**用户故事：** 作为 App 集成方，我希望仓库提供一个可独立打开和构建的 iOS 示例 App，以便直接观察 HybridBridgeKit 在真实 `WKWebView` 容器中的接入方式和交互效果。

#### 验收标准

1. 当开发者打开示例工程时，系统应提供独立的 Xcode iOS App 工程。
2. 当示例 App 构建时，系统应通过本地 Swift Package 依赖引用根目录的 `HybridBridgeKit`。
3. 当示例 App 启动时，系统应加载本地 HTML 页面，并自动注入 `window.HybridBridge`。
4. 当网页触发 Promise、callback 或并发调用时，系统应由原生 handler 返回结构化 JSON 数据。
5. 当原生按钮触发事件时，系统应向网页广播事件并在页面日志中展示。
6. 当本地 simulator 工具可用时，系统应能通过 `xcodebuild` 构建示例 App。

### 需求 8：生产级安全检验 API

**用户故事：** 作为需要在生产环境开放敏感 bridge 能力的 App 团队，我希望框架提供可配置、可组合、可测试的安全检验 API，以便不同网页、不同 handler 和不同业务权限可以拥有明确边界，而不是依赖业务代码零散手写判断。

#### 验收标准

1. 当业务需要判断当前页面是否可信时，系统应提供 `HybridBridgePageTrustPolicy: Sendable`，并支持按 scheme、精确 host、host 后缀、path 前缀、localhost 和 file URL 进行评估。
2. 当创建 `HybridBridgeConfiguration` 时，系统应允许配置默认页面信任策略，用于 WebView 导航和普通 handler 的基础安全判断。
3. 当注册敏感 handler 时，系统应允许为 `register(name:handler:)` 和 `registerAsync(name:handler:)` 传入 handler 级 trust policy；handler 执行前应基于当前页面 URL 再次校验。
4. 当 handler 级 trust policy 与全局配置同时存在时，系统应使用更严格的 handler 级策略保护该 handler；未通过校验时应返回统一结构化错误。
5. 当业务需要描述 handler 权限时，系统应提供 `HybridBridgeHandlerPolicy: Sendable`，并支持 `requiresTrustedPage`、`maxParamsBytes`、`maxResponseBytes`、`requiresUserGesture` 和 rate limit 等约束。
6. 当消息体超过配置的 `maxMessageBytes`、`maxParamsBytes` 或 `maxResponseBytes` 时，系统应拒绝该请求或响应，并返回 `payloadTooLarge` 结构化错误。
7. 当请求方法名为空、过长、包含非法字符或命中保留前缀时，系统应拒绝该消息，并返回 `invalidMethod` 结构化错误。
8. 当配置方法名规则时，系统应支持 `allowedMethodPattern` 和 `reservedMethodPrefixes`，默认只允许适合 bridge method 的安全字符集和长度。
9. 当业务注册 token、用户资料、支付等敏感接口时，系统应提供 `registerSensitive` 或等价便捷 API，默认启用可信页面校验、更严格 payload 限制、更短超时和强制脱敏日志。
10. 当 handler 执行时，系统应向 handler 提供 `BridgeRequestContext: Sendable` 或等价上下文，至少包含当前 URL、origin、是否主 frame、页面 session id 和安全评估结果。
11. 当页面开始新导航时，系统应生成新的 page session id；请求和响应都应绑定 session id，旧页面的迟到响应应被忽略并记录 debug 日志。
12. 当启用速率限制时，系统应提供 `HybridBridgeRateLimitPolicy: Sendable`，并支持按 handler 名称限制指定时间窗口内的最大调用次数。
13. 当某个 handler 触发 rate limit 时，系统应返回 `rateLimited` 结构化错误，并且不执行业务 handler。
14. 当启用 nonce 握手时，系统应由原生为当前页面 session 生成一次性 nonce，JavaScript bridge 后续消息必须携带 nonce；nonce 缺失或不匹配时应返回 `invalidNonce` 或拒绝消息。
15. 当页面重新加载、导航中断或 WebView 释放时，系统应清理 page session、nonce、pending request、超时任务和 rate limit 临时状态。
16. 当 debug 日志开启时，系统应记录页面信任失败、handler policy 拒绝、payload 超限、方法名非法、session 失效、rate limit 和 nonce 校验失败，但不得输出 token、cookie、Authorization header 或完整 payload。
17. 当 H5 示例或独立示例 App 包含本地 HTML 时，系统应提供 CSP 安全建议或示例配置，并说明 CSP 是 H5 侧防护建议，不替代原生 bridge 安全校验。
18. 当安全策略拒绝请求时，Swift 和 JavaScript 两端应继续使用统一错误结构 `{ code, message, details }`，并保证请求 exactly-once 完成。
19. 当用户仅需要当前基础能力时，新增安全 API 应保持向后兼容；现有 `register`、`registerAsync`、`callJavaScript` 和 `emit` 调用方式不应被破坏。
20. 当新增安全能力完成时，测试应覆盖页面信任策略、handler 级策略、payload 大小限制、方法名校验、敏感 handler、请求上下文、page session 隔离、rate limit、nonce 握手、日志脱敏和向后兼容行为。
