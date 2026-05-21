# 设计：HybridBridgeKit

## 概览

HybridBridgeKit 是一个多 target 的 Swift Package。它将平台无关的桥接核心、浏览器侧 JavaScript 和 WebKit 集成分层实现。设计遵循 `requirements.md` 中的需求，优先保证 Swift 6 严格并发安全、iOS 13 兼容、零第三方依赖和生产级生命周期管理。

## 架构

```mermaid
flowchart TD
    H5["H5 页面\nwindow.HybridBridge"] -->|postMessage 请求| WebKit["HybridBridgeWebKit\n@MainActor"]
    WebKit -->|BridgeRequest + 页面上下文| Security["安全策略层\nTrustPolicy + HandlerPolicy + Session + Nonce + RateLimit"]
    Security -->|通过校验| Core["HybridBridgeCore\nSendable 模型 + actor"]
    Security -->|拒绝| WebKit
    Core -->|分发| Handler["原生 Handler\n@Sendable 闭包 / async"]
    Handler -->|Result<JSONValue, BridgeError>| Core
    Core -->|BridgeResponse| WebKit
    WebKit -->|固定 JS 回调| H5
    WebKit -->|事件广播| H5
```

## 组件设计

### HybridBridgeCore

职责：

- 定义 `JSONValue`、`BridgeMessage`、`BridgeRequest`、`BridgeResponse` 和 `BridgeError`。
- 提供使用 `@Sendable` 的 `BridgeHandler` 和 `AsyncBridgeHandler` 类型别名。
- 提供并发安全的 handler 注册表。
- 提供 pending request 管理、超时控制、取消和取消全部能力，并保证 exactly-once 完成语义。
- 提供 `BridgeCallbackManager`，统一生成 request id、创建 request、挂起 completion，并按 `BridgeResponse.id` 完成回调。
- Core 层不依赖 WebKit、UIKit、SwiftUI、Combine 或平台 UI 能力。

并发模型：

- public 值类型遵守 `Sendable`。
- 可变共享状态放在 actor 或小范围 lock 封装中。
- 请求分发时捕获当前 handler 快照。
- handler registry、request id 和 pending request 存储都通过 actor 建立明确同步边界。
- 闭包 handler 的重复完成通过 exactly-once gate 竞争。
- pending request 的成功、失败、取消、超时和取消全部路径都会先移除存储并取消超时任务，确保回调只触发一次。

### HybridBridgeJavaScript

职责：

- 暴露 `HybridBridgeJavaScript.source`。
- 暴露 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)`，允许按业务超时生成同协议源码。
- 定义 `window.HybridBridge.call(name, params)` 的 Promise 行为。
- 定义 `window.HybridBridge.call(name, params, callback)` 的 callback 兼容行为。
- 定义 `window.HybridBridge.on(event, handler)` 的事件订阅行为。
- 定义 `window.HybridBridge.register(name, handler)` 的 native-to-web RPC handler 注册行为。
- 支持请求超时，超时后按 `{ code, message, details }` 错误协议 reject Promise，并通知 callback。
- 通过 pending 表删除机制保护重复响应，完成后的重复响应会被忽略。
- 对异常原生响应做保护，避免抛出未捕获异常。
- H5 手动引入和 WebKit 自动注入都使用同一个源码生成器，保持消息协议一致。

请求协议：

```json
{
  "id": "request-id",
  "method": "methodName",
  "params": {},
  "callbackId": "optional-callback-id"
}
```

响应协议：

```json
{
  "id": "request-id",
  "result": {},
  "error": {
    "code": "errorCode",
    "message": "Human readable message",
    "details": {}
  }
}
```

### HybridBridgeWebKit

职责：

- 提供 `@MainActor HybridBridgeWebView`。
- 提供 `@MainActor HybridBridgeViewController`。
- 配置 `WKWebViewConfiguration`、`WKUserContentController`、user script、message handler proxy、navigation delegate 和 UI delegate。
- 应用 `HybridBridgeConfiguration` 中的 allowed hosts、blocked schemes、timeout、日志、cookie、user agent 和额外脚本配置。
- 将 `HybridBridgeCookie` 转为 `HTTPCookie` 并写入 `WKHTTPCookieStore`。
- 暴露 `HybridBridgeLoadingState`，记录 idle、开始加载、提交、完成、失败和取消等状态。
- `callJavaScript(method:params:)` 创建独立 request id，通过 `BridgeCallbackManager` 挂起 pending，并按网页返回的 `BridgeResponse.id` 完成。
- 通过 `HybridBridgeLogger` 记录注册、覆盖、移除、调用开始、响应接收、超时、取消、导航拒绝、消息、响应、晚到响应、pending 批量取消、加载状态、cookie 和生命周期事件，日志默认关闭并对 payload 脱敏。
- 页面开始导航时将未完成的 native-to-web request 统一失败为 `navigationInterrupted`。
- 释放时将未完成的 native-to-web request 统一失败为 `webViewUnavailable`，并清理 WebKit handler、观察者、超时任务和 pending callback。
- 收到格式错误但可提取 `id` 的消息时，返回同一 `id` 的 `invalidMessage` 响应；无法提取 `id` 的消息只记录脱敏日志并丢弃。
- 在 handler 执行前创建 `BridgeRequestContext`，包含当前 URL、origin、主 frame 信息、页面 session id、nonce 状态和信任评估结果。
- 在 handler 执行前应用 handler 级安全策略，包括页面信任、payload 大小、方法名、rate limit、nonce 和敏感接口默认约束。

主 actor 边界：

- 所有 WebKit 和 UIKit 引用都隔离在 `@MainActor`。
- `WeakScriptMessageHandler` 也隔离在 `@MainActor`，仅弱持有真实 delegate，避免 `WKUserContentController` 强持有业务容器造成循环引用。
- Core 回调 WebKit 时，通过 `await MainActor.run` 或主 actor 隔离方法执行。
- Core 保持平台无关，不持有 WebKit 对象。

### 安全策略层

新增安全策略层位于 Core 与 WebKit 的边界之间：策略模型放在 Core 中保持 `Sendable` 和可测试，WebKit 负责提供当前页面 URL、session、nonce 和主 frame 信息。安全策略先于业务 handler 执行；只要任一策略拒绝，请求不会进入业务 handler，并返回统一 `BridgeError`。

#### 页面信任策略

`HybridBridgePageTrustPolicy` 用于判断当前页面是否可信：

- `allowedSchemes`：默认只允许 `https`，必要时可显式加入 `http`。
- `exactHosts`：精确 host 白名单。
- `hostSuffixes`：允许业务主域和子域名，例如 `example.com` 匹配 `m.example.com`。
- `pathPrefixes`：限制敏感接口只允许特定路径调用。
- `allowsLocalhost`：只用于本地调试，默认关闭。
- `allowsFileURLs`：只用于本地示例或离线页面，默认关闭。

导航 allowlist 仍由 `HybridBridgeConfiguration` 负责；handler 级 trust policy 是第二道校验，用于保护 `auth.token`、`payment.*` 等敏感能力。

#### Handler 权限策略

`HybridBridgeHandlerPolicy` 描述单个 handler 的安全边界：

- `trustPolicy`：handler 专属页面信任策略。
- `requiresTrustedPage`：是否要求页面通过信任策略。
- `maxParamsBytes`：请求参数最大编码体积。
- `maxResponseBytes`：响应最大编码体积。
- `requiresUserGesture`：是否要求当前请求来自用户手势。iOS 13 无法可靠从 WebKit 自动获取所有手势信息，因此第一版通过 JS bridge 标记和业务上下文传入，框架负责校验字段存在与时效。
- `rateLimitPolicy`：按 handler 限制时间窗口内调用次数。
- `requiresNonce`：是否要求页面 session nonce 匹配。
- `isSensitive`：敏感接口标记，默认启用更严格限制和强制日志脱敏。

同一个 handler 同时存在全局策略和局部策略时，局部策略优先；缺省字段继承全局默认值。

#### 方法名校验

框架在解码后、路由前执行方法名校验：

- 默认允许字符集为字母、数字、点、下划线和短横线。
- 默认最大长度为 80。
- 空字符串、非法字符、过长方法名、命中保留前缀的方法名会被拒绝。
- 保留前缀默认包含 `__HybridBridge`、`webkit.` 和 `internal.`，允许业务追加。

#### Payload 大小限制

框架在三个位置执行大小限制：

- H5 到原生的完整消息体：`maxMessageBytes`。
- 请求参数：handler policy 的 `maxParamsBytes`。
- 原生或 H5 返回结果：handler policy 的 `maxResponseBytes`。

大小计算以 JSON 编码后的字节数为准。超限返回 `payloadTooLarge`，并在 debug 日志中只记录 id、method 和大小，不记录完整 payload。

#### Page Session 与 Nonce

每次主 frame 导航开始时，WebKit 层生成新的 `pageSessionID` 和可选 nonce。自动注入的 JavaScript bridge 会在消息中携带 session id 与 nonce：

```json
{
  "id": "request-id",
  "sessionId": "page-session-id",
  "nonce": "session-nonce",
  "method": "methodName",
  "params": {}
}
```

WebKit 收到消息时先校验 session id 和 nonce。旧页面的迟到响应、缺失 nonce 或 nonce 不匹配的消息会被拒绝或忽略，并记录脱敏 debug 日志。

#### Rate Limit

`HybridBridgeRateLimitPolicy` 按 handler 名称、页面 session 和时间窗口计数。状态由 actor 管理，避免并发请求下计数竞争。超过限制时返回 `rateLimited`，不执行业务 handler。

#### 敏感接口便捷注册

`registerSensitive` 和 `registerSensitiveAsync` 是 handler 注册的安全封装：

- 默认 `requiresTrustedPage = true`。
- 默认 `requiresNonce = true`。
- 默认拒绝 file URL 和 localhost。
- 默认使用更小的 payload 限制和更短超时。
- 默认开启强制日志脱敏。

这些 API 不替代普通 `register` 和 `registerAsync`；现有 API 保持向后兼容。

## Public 接口

```swift
public enum JSONValue: Sendable, Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null
}

public struct BridgeRequest: Sendable, Codable, Equatable {
    public let id: String
    public let method: String
    public let params: JSONValue
    public let callbackId: String?
}

public struct BridgeResponse: Sendable, Codable, Equatable {
    public let id: String
    public let result: JSONValue?
    public let error: BridgeError?
}

public struct BridgeError: Error, Sendable, Codable, Equatable {
    public let code: String
    public let message: String
    public let details: JSONValue?
}
```

```swift
public typealias BridgeHandler =
    @Sendable (BridgeRequest, @escaping @Sendable (Result<JSONValue, BridgeError>) -> Void) -> Void

public typealias AsyncBridgeHandler =
    @Sendable (BridgeRequest) async throws -> JSONValue
```

```swift
public struct HybridBridgeConfiguration: Sendable {
    public var allowedHosts: Set<String>
    public var blockedSchemes: Set<String>
    public var timeout: TimeInterval
    public var debugLoggingEnabled: Bool
    public var autoInjectJavaScript: Bool
    public var customUserAgent: String?
    public var cookies: [HybridBridgeCookie]
    public var extraUserScripts: [HybridBridgeUserScript]
    public var allowsFileURLs: Bool
    public var defaultTrustPolicy: HybridBridgePageTrustPolicy
    public var defaultHandlerPolicy: HybridBridgeHandlerPolicy
    public var maxMessageBytes: Int
    public var allowedMethodPattern: String
    public var reservedMethodPrefixes: Set<String>
    public var nonceMode: HybridBridgeNonceMode
}
```

同名 handler 重复注册时，`BridgeRouter.register` 和 `BridgeRouter.registerAsync` 会返回是否发生覆盖；`HybridBridgeWebView` 在 debug 日志开启时记录 `handlerOverridden` 事件。该日志只包含 handler 名称，不输出请求或响应 payload。

新增安全接口草案：

```swift
public struct HybridBridgePageTrustPolicy: Sendable, Codable, Equatable {
    public var allowedSchemes: Set<String>
    public var exactHosts: Set<String>
    public var hostSuffixes: Set<String>
    public var pathPrefixes: Set<String>
    public var allowsLocalhost: Bool
    public var allowsFileURLs: Bool
}

public struct HybridBridgeHandlerPolicy: Sendable, Codable, Equatable {
    public var trustPolicy: HybridBridgePageTrustPolicy?
    public var requiresTrustedPage: Bool
    public var maxParamsBytes: Int?
    public var maxResponseBytes: Int?
    public var requiresUserGesture: Bool
    public var rateLimitPolicy: HybridBridgeRateLimitPolicy?
    public var requiresNonce: Bool
    public var isSensitive: Bool
}

public struct HybridBridgeRateLimitPolicy: Sendable, Codable, Equatable {
    public var maxCalls: Int
    public var interval: TimeInterval
}

public struct BridgeRequestContext: Sendable, Codable, Equatable {
    public var url: URL?
    public var origin: String?
    public var isMainFrame: Bool
    public var pageSessionID: String?
    public var isTrustedPage: Bool
    public var userGesture: Bool
}

public enum HybridBridgeNonceMode: String, Sendable, Codable, Equatable {
    case disabled
    case enabled
    case requiredForSensitiveHandlers
}
```

WebKit 注册 API 增加向后兼容重载：

```swift
@MainActor
public func register(
    name: String,
    policy: HybridBridgeHandlerPolicy?,
    handler: @escaping BridgeHandler
)

@MainActor
public func registerAsync(
    name: String,
    policy: HybridBridgeHandlerPolicy?,
    handler: @escaping AsyncBridgeHandler
)

@MainActor
public func registerSensitiveAsync(
    name: String,
    trustPolicy: HybridBridgePageTrustPolicy?,
    handler: @escaping AsyncBridgeHandler
)
```

## 错误处理

Core 错误使用稳定字符串 code：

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

JavaScript API 接收与原生一致的错误结构。调试日志记录错误 code、请求 id 和 method 名称，但不输出完整敏感 payload。

## 安全设计

- 当 host 不在 allowlist 中，或 scheme 被阻止时，导航会被拒绝。
- 消息 payload 只作为数据解码，绝不作为动态 JavaScript 执行。
- 原生调网页时只调用固定 bridge callback 函数，并使用 JSON 编码参数。
- file URL 只有在配置显式允许时才能使用。
- 调试日志默认关闭，开启后默认脱敏 payload。
- handler 执行前应用页面信任、handler policy、payload 大小、方法名、session、nonce 和 rate limit 检查。
- page session id 随主 frame 导航更新，用于隔离旧页面迟到响应。
- nonce 由原生生成并注入给当前页面 session，用于降低非预期脚本伪造 bridge 消息的风险。
- token、cookie、Authorization header 和完整 payload 不进入默认日志。
- README、测试 fixture、DocC 和示例 HTML 提供 CSP 建议；CSP 是 H5 侧辅助防护，不替代原生校验。

## 测试策略

- Core 单元测试验证编码、Sendable 跨任务传递、handler registry、并发分发、超时、取消和 exactly-once 完成。
- JavaScript 协议测试验证内置脚本包含必要 API 和响应处理逻辑。
- JavaScript fixture 测试读取 `Tests/HybridBridgeJavaScriptTests/Fixtures/bridge-example.html`，确保 README 说明的 Promise、callback、事件、native-to-web RPC、敏感接口和 CSP 示例持续存在。
- WebKit 测试验证不依赖真实 UI 的配置决策，包括导航策略、user script 构造、cookie 模型、user agent 配置和弱代理行为。
- 安全策略测试覆盖页面信任策略、handler policy 合并、payload 大小限制、方法名校验、敏感 handler 默认策略、请求上下文、session 隔离、nonce 握手和 rate limit。
- 并发压力测试覆盖 rate limit 计数、session 轮换、超时和响应同时发生时仍保持 exactly-once。
- 日志测试覆盖安全拒绝事件脱敏，确保 token、cookie、Authorization header 和完整 payload 不出现在日志字符串中。
- 构建验证运行 `swift build` 和 `swift test`。
- simulator 验证为可选项；当宿主机器具备 iOS simulator 能力时，可使用 `xcodebuild` 执行。

## 需求追踪

| 需求 | 设计覆盖 |
| --- | --- |
| R1 | Sendable 模型、@Sendable handler、actor/lock、@MainActor WebKit 边界 |
| R2 | Package manifest、零依赖、不依赖 SwiftUI/Combine/iOS 14+ API |
| R3 | Core 消息模型、注册表、请求路由、pending request 管理 |
| R4 | JavaScript source、Promise/callback/event API |
| R5 | WebKit 容器、配置、导航、生命周期清理 |
| R6 | README、DocC、示例 HTML、CI、构建和测试验证 |
| R7 | 独立 UIKit 示例 App、本地 package 依赖、本地 HTML、原生 handler、事件广播、xcodebuild 验证 |
| R8 | 页面信任策略、handler policy、payload 限制、方法名校验、敏感接口、上下文、session、rate limit、nonce、CSP 建议 |

## 独立示例 App 设计

示例 App 位于 `Examples/HybridBridgeExampleApp/`，使用独立 Xcode 工程承载，不依赖 SwiftUI。工程通过本地 Swift Package 引用仓库根目录的 `HybridBridgeKit` product。

示例 App 采用 UIKit 架构：

- `AppDelegate` 和 `SceneDelegate` 负责 iOS 13 生命周期。
- `ViewController` 创建 `HybridBridgeWebView`，加载 App bundle 内的 `WebContent/index.html`。
- `ViewController` 注册 `device.info` 和 `echo` 原生 handler。
- 顶部原生按钮调用 `emit(event:payload:)` 向网页广播事件。
- HTML 页面提供 Promise 调原生、callback 调原生、并发调用和事件日志展示。

示例 App 的 `HybridBridgeConfiguration` 开启 `allowsFileURLs`，用于加载本地 HTML；生产网络场景仍应配置 `allowedHosts`。
