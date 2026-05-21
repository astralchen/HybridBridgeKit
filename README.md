# HybridBridgeKit

HybridBridgeKit 是一个面向生产环境的网页与原生交互 Swift Package。它兼容 iOS 13，使用 Swift 6 语言模式，零第三方依赖，基于 `WKWebView` 提供安全的 JavaScript bridge、Promise/callback 双协议、闭包与 async/await 双 handler API，并按 Swift 6 strict concurrency 要求设计。

## 特性

- iOS 最低版本：iOS 13。
- Swift tools：6.0。
- Swift 语言模式：Swift 6。
- 依赖：无第三方依赖。
- Web 容器：基于 `WKWebView`。
- H5 调原生：支持 Promise 与 callback 兼容模式。
- 原生调 H5：支持事件广播与固定 bridge 入口调用。
- 并发安全：Core 值类型满足 `Sendable`，可变状态由 actor 隔离，WebKit 类型隔离在 `@MainActor`。
- 安全默认值：默认阻止 `javascript:`、`data:`，默认不允许 file URL，生产环境建议配置 host allowlist。

## 模块

Package 提供以下 product：

- `HybridBridgeKit`：完整能力，包含 Core、JavaScript、WebKit 三个模块。
- `HybridBridgeCore`：桥接协议、JSON 类型、错误类型、路由与 pending 管理。
- `HybridBridgeJavaScript`：内置 `window.HybridBridge` 脚本。
- `HybridBridgeWebKit`：`WKWebView` 容器、配置、导航策略、JS 注入和 UIKit 视图控制器。

SwiftPM product 可以包含多个 module，因此业务代码按需导入具体模块：

```swift
import HybridBridgeCore
import HybridBridgeWebKit
```

## HybridBridgeCore

`HybridBridgeCore` 是平台无关的桥接核心，不依赖 WebKit、UIKit、SwiftUI 或 Combine。它定义完整消息协议：

- 请求字段：`id`、`method`、`params`、`callbackId`。
- 响应字段：`id`、`result`、`error`。
- 统一消息：`BridgeMessage.request(BridgeRequest)` 与 `BridgeMessage.response(BridgeResponse)`。

Core 提供：

- `JSONValue`：替代 `Any` 的结构化 JSON 载荷，满足 `Sendable`。
- `BridgeRouter`：并发安全的 handler 注册、覆盖、移除和调用路由。
- `PendingRequestStore`：pending callback 管理，支持完成、取消、取消全部和超时自动失败。
- `BridgeCallbackManager`：生成 request id、创建请求、挂起 completion、按 response id 完成回调。
- `BridgeError`：稳定错误码，包括 `invalidMessage`、`handlerNotFound`、`handlerFailed`、`requestTimedOut`、`requestCancelled` 等。

共享状态同步边界全部显式化：handler registry、request id、pending request 都由 actor 隔离；单个闭包 handler 的重复完成由内部 exactly-once gate 保护。多线程同时注册、调用、取消、超时时不会暴露非线程安全可变状态。

## HybridBridgeWebKit

`HybridBridgeWebKit` 提供两个主入口：

- `HybridBridgeWebView`：可直接嵌入 UIKit 视图层级的 `WKWebView` 子类。
- `HybridBridgeViewController`：封装好 `HybridBridgeWebView` 的 UIKit 视图控制器。

WebKit 相关对象全部约束在主 actor 边界内，包含 `WKWebView`、`WKUserContentController`、`WKScriptMessageHandler`、`WKNavigationDelegate` 和 `WKUIDelegate`。这样可以让 Swift 6 strict concurrency 清楚地区分平台 UI/WebKit 操作与后台 handler 执行。

容器负责管理：

- `WKUserContentController` 和内置 bridge 脚本注入。
- 自动注入脚本使用 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)` 生成，和 H5 手动引入的协议保持一致。
- 弱引用 `WKScriptMessageHandler` 代理，避免 WebKit 常见循环引用。
- 导航策略，拒绝未授权 host、未知 scheme 和被阻止 scheme。
- `loadingState` 加载状态，覆盖开始、提交、完成、失败和进程终止。
- cookie 写入 `WKHTTPCookieStore`。
- `customUserAgent` 配置。
- 调试日志，默认关闭，开启后只输出 method、request id、导航和状态，不打印完整 payload。
- 释放时移除 message handler 和 user scripts。

## HybridBridgeJavaScript

`HybridBridgeJavaScript` 内置浏览器侧 bridge，默认导出 `HybridBridgeJavaScript.source`。这份源码会安装 `window.HybridBridge`，并使用与原生一致的消息协议。

支持能力：

- `window.HybridBridge.call(name, params)`：返回 Promise。
- `window.HybridBridge.call(name, params, callback)`：兼容旧 H5 callback 风格，并在请求中携带 `callbackId`。
- `window.HybridBridge.on(event, handler)`：监听原生广播事件。
- `window.HybridBridge.register(name, handler)`：注册可被原生 `callJavaScript` 调用的网页 handler。
- 请求超时：默认 30000 毫秒，自动注入时使用 `HybridBridgeConfiguration.timeout`。
- 重复回调保护：响应完成后立即删除 pending 项，后续重复响应会被忽略。
- 异常响应保护：格式错误或异常事件不会抛出到页面主流程。

手动导出 JS 源码：

```swift
let source = HybridBridgeJavaScript.source
let customTimeoutSource = HybridBridgeJavaScript.makeSource(timeoutMilliseconds: 15_000)
```

这样可以把同一份 JS 协议放到 H5 构建产物中手动引入；App 侧自动注入也使用同一个生成器，避免 H5 手动引入和原生自动注入出现协议分叉。

## 安装

在 Xcode 中添加 Swift Package：

1. 打开项目。
2. 选择 `File > Add Package Dependencies...`。
3. 输入仓库地址。
4. 选择需要的 product，常规 App 选择 `HybridBridgeKit` 即可。

也可以在 `Package.swift` 中添加依赖：

```swift
.package(url: "https://example.com/HybridBridgeKit.git", from: "0.1.0")
```

然后在 target 中依赖 product：

```swift
.product(name: "HybridBridgeKit", package: "HybridBridgeKit")
```

## 30 秒快速接入

创建 `HybridBridgeWebView`：

```swift
import HybridBridgeCore
import HybridBridgeWebKit

@MainActor
func makeBridgeWebView() -> HybridBridgeWebView {
    let configuration = HybridBridgeConfiguration(
        allowedHosts: ["example.com"],
        timeout: 30,
        debugLoggingEnabled: false,
        autoInjectJavaScript: true,
        customUserAgent: "MyApp/1.0"
    )

    let webView = HybridBridgeWebView(bridgeConfiguration: configuration)

    webView.register(name: "device.info") { request, completion in
        completion(.success(.object([
            "platform": .string("iOS"),
            "minimum": .string("13"),
            "bridge": .string("HybridBridgeKit")
        ])))
    }

    webView.registerAsync(name: "echo") { request in
        request.params
    }

    return webView
}
```

加载页面：

```swift
let url = URL(string: "https://example.com/index.html")!
webView.load(URLRequest(url: url))
```

## 原生注册 Handler

闭包 handler 适合接入已有 callback 代码：

```swift
webView.register(name: "user.profile") { request, completion in
    completion(.success(.object([
        "id": .string("u_001"),
        "name": .string("Chen")
    ])))
}
```

async handler 适合新代码：

```swift
webView.registerAsync(name: "settings.read") { request in
    .object([
        "theme": .string("system"),
        "pushEnabled": .bool(true)
    ])
}
```

移除 handler：

```swift
webView.unregister(name: "settings.read")
```

同名 handler 重复注册时，新 handler 会覆盖旧 handler。开启 `debugLoggingEnabled` 后会输出脱敏的 `handlerOverridden` 日志，只包含 handler 名称，不输出 payload。

handler 类型均为 `@Sendable`，跨并发边界捕获对象时需要确保捕获内容符合 Swift 并发安全要求。涉及 UIKit、WebKit 或其他主线程资源时，请显式回到 `MainActor`。

## H5 调原生

Promise 风格：

```javascript
const result = await window.HybridBridge.call('device.info', {});
console.log(result);
```

callback 兼容风格：

```javascript
window.HybridBridge.call('device.info', {}, function (response) {
  if (response.error) {
    console.log(response.error.code, response.error.message);
    return;
  }

  console.log(response.result);
});
```

并发调用：

```javascript
const jobs = Array.from({ length: 100 }, function (_, index) {
  return window.HybridBridge.call('echo', { index: index });
});

const values = await Promise.all(jobs);
console.log(values.length);
```

错误统一为：

```json
{
  "code": "handlerNotFound",
  "message": "未找到原生 handler：missing.handler",
  "details": {
    "method": "missing.handler"
  }
}
```

## 原生调 H5

事件广播：

```swift
webView.emit(event: "native.event", payload: .object([
    "message": .string("来自原生的事件"),
    "time": .number(Date().timeIntervalSince1970)
]))
```

H5 订阅事件：

```javascript
const off = window.HybridBridge.on('native.event', function (payload) {
  console.log(payload);
});

// 不再监听时调用
off();
```

H5 注册可被原生调用的 handler：

```javascript
const unregister = window.HybridBridge.register('web.info', function (payload) {
  return {
    title: document.title,
    received: payload
  };
});

// 不再提供该 handler 时调用
unregister();
```

原生 RPC 调用网页：

```swift
let result = try await webView.callJavaScript(
    method: "web.info",
    params: .object(["message": .string("hello")])
)
```

`callJavaScript(method:params:)` 会为每次调用创建独立 request id，并等待 H5 按同一 id 返回 `BridgeResponse`。每个请求都有独立 timeout；超时、页面跳转、WebView 释放、JS 执行失败和响应返回同时发生时，只会产生一个最终结果。后到响应会被忽略，开启 debug 日志时会记录为 late response。

## 配置

`HybridBridgeConfiguration` 是 `Sendable` 值类型：

```swift
let configuration = HybridBridgeConfiguration(
    allowedHosts: ["example.com", "m.example.com"],
    blockedSchemes: ["javascript", "data"],
    timeout: 30,
    debugLoggingEnabled: false,
    autoInjectJavaScript: true,
    customUserAgent: "MyApp/1.0",
    cookies: [
        HybridBridgeCookie(
            name: "session",
            value: "value",
            domain: "example.com"
        )
    ],
    extraUserScripts: [
        HybridBridgeUserScript(
            source: "window.AppVersion = '1.0';",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
    ],
    allowsFileURLs: false,
    defaultTrustPolicy: HybridBridgePageTrustPolicy(
        exactHosts: ["m.example.com"],
        pathPrefixes: ["/app"]
    ),
    defaultHandlerPolicy: HybridBridgeHandlerPolicy(maxParamsBytes: 16 * 1024),
    maxMessageBytes: 64 * 1024,
    nonceMode: .requiredForSensitiveHandlers
)
```

配置说明：

| 配置 | 默认值 | 说明 |
| --- | --- | --- |
| `allowedHosts` | `[]` | 允许加载的 HTTP/HTTPS host。生产环境必须配置。 |
| `blockedSchemes` | `["javascript", "data"]` | 阻止加载的 URL scheme。 |
| `timeout` | `30` | bridge 请求超时时间，单位秒。 |
| `debugLoggingEnabled` | `false` | 是否开启调试日志。 |
| `autoInjectJavaScript` | `true` | 是否自动注入 `window.HybridBridge`。 |
| `customUserAgent` | `nil` | 自定义 UA。 |
| `cookies` | `[]` | 预置 cookie 配置。 |
| `extraUserScripts` | `[]` | 额外注入脚本。 |
| `allowsFileURLs` | `false` | 是否允许加载 file URL。 |
| `defaultTrustPolicy` | 由 `allowedHosts` 派生 | 默认页面信任策略。 |
| `defaultHandlerPolicy` | 空策略 | 默认 handler 安全策略。 |
| `maxMessageBytes` | `65536` | 单条 bridge 消息最大 JSON 字节数。 |
| `allowedMethodPattern` | 安全 method 字符集 | 方法名校验规则。 |
| `reservedMethodPrefixes` | `__HybridBridge`、`webkit.`、`internal.` | 保留方法名前缀。 |
| `nonceMode` | `.disabled` | nonce 握手模式。 |

## 并发安全模型

HybridBridgeKit 按 Swift 6 strict concurrency 约束实现：

- `JSONValue`、`BridgeRequest`、`BridgeResponse`、`BridgeError` 均满足 `Sendable`。
- `BridgeHandler` 与 `AsyncBridgeHandler` 均为 `@Sendable`。
- handler registry 与 pending request 由 actor 隔离。
- 同名 handler 覆盖行为确定，Core 会返回覆盖状态，WebKit debug 日志会记录覆盖事件。
- handler 注册、移除与请求进入并发发生时，请求开始后会使用已捕获的 handler 快照。
- native-to-web pending request 按 id 独立匹配响应，1000 级并发测试覆盖无错配、无重复回调、无 pending 泄漏。
- `HybridBridgeWebView` 与 `HybridBridgeViewController` 标注 `@MainActor`。
- `WKWebView`、`WKUserContentController`、navigation delegate、script message handler 生命周期只在主 actor 边界内操作。
- pending request 使用 exactly-once 完成语义，成功、失败、超时、取消、页面跳转、WebView 释放之间只允许一个最终结果。

不要在 handler 中捕获非线程安全的可变对象。确实需要访问主线程对象时，使用：

```swift
webView.registerAsync(name: "ui.title") { request in
    await MainActor.run {
        .string("当前页面标题")
    }
}
```

## 安全建议

- 生产环境必须设置 `allowedHosts`，不要使用空 allowlist 加载远程页面。
- 不要打开 `allowsFileURLs`，除非加载的是 App bundle 内可信 HTML。
- 不要把用户输入拼接成 JavaScript 执行；通过 `JSONValue` 传递结构化数据。
- 不要在 debug 日志中打印完整 token、cookie、手机号、身份证号等敏感 payload。
- H5 与原生双方都应对未知 method、非法参数、重复响应保持幂等处理。
- bridge method 命名建议使用命名空间，例如 `device.info`、`user.profile`、`settings.read`。

### Handler 级安全策略

敏感接口建议使用 handler 级策略，不要只依赖导航 allowlist：

```swift
let tokenPolicy = HybridBridgePageTrustPolicy(
    exactHosts: ["m.example.com"],
    pathPrefixes: ["/app/secure"]
)

webView.registerSensitiveAsync(name: "auth.token", trustPolicy: tokenPolicy) { _ in
    .object([
        "tokenPreview": .string("redacted"),
        "note": .string("生产环境建议由原生代理请求后端，H5 不直接持有 token")
    ])
}
```

普通 handler 也可以显式配置限制：

```swift
webView.registerAsync(
    name: "user.profile",
    policy: HybridBridgeHandlerPolicy(
        trustPolicy: tokenPolicy,
        requiresTrustedPage: true,
        maxParamsBytes: 4 * 1024,
        maxResponseBytes: 8 * 1024,
        requiresUserGesture: false,
        rateLimitPolicy: HybridBridgeRateLimitPolicy(maxCalls: 20, interval: 60),
        requiresNonce: true
    )
) { request in
    .object(["ok": .bool(true)])
}
```

框架会在业务 handler 执行前校验 method、payload 大小、页面信任、session、nonce、用户手势和 rate limit。拒绝时统一返回 `{ code, message, details }`，并且不执行业务 handler。

### Token 获取建议

如果 H5 只是为了调用后端接口，优先让原生提供 `api.request` 一类代理接口，由原生携带 token 请求后端，再把业务结果返回 H5。只有确实需要把 token 交给网页时，才使用 `registerSensitiveAsync`，并收紧 host、path、nonce、payload 和 rate limit。

### CSP 建议

H5 页面建议配置 CSP，例如：

```html
<meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self'">
```

CSP 是网页侧辅助防护，不能替代原生 bridge 的页面信任、nonce、payload 和 handler policy 校验。

## 生产级行为

- 默认只允许明确配置的 `http`、`https` host；`file` 仅在 `allowsFileURLs` 开启时允许。
- 未知 scheme、未授权 host 会被导航策略拒绝并记录 `navigationBlocked`。
- 格式错误消息会记录 `invalidMessage`；如果消息体携带 `id`，原生会按该 `id` 返回结构化 `invalidMessage` 错误。
- 原生不会执行消息体中的动态 JavaScript，只调用固定的 `window.__HybridBridgeCallFromNative`、`window.__HybridBridgeReceiveResponse` 和 `window.__HybridBridgeEmitEvent`。
- Swift 和 JavaScript 两端都使用 pending 删除和 exactly-once gate 防止重复 resolve/reject。
- `HybridBridgeLogger` 默认静默；开启后记录 handler 注册/覆盖/移除、调用开始、响应接收、超时、取消、导航拒绝、晚到响应和生命周期事件，payload 始终脱敏。

## 错误码

| 错误码 | 含义 |
| --- | --- |
| `invalidMessage` | 消息格式错误或无法解码。 |
| `handlerNotFound` | 未找到对应原生 handler。 |
| `handlerFailed` | handler 执行失败。 |
| `requestTimedOut` | 请求超时。 |
| `requestCancelled` | 请求被取消。 |
| `duplicateCompletion` | 重复完成同一请求。 |
| `webViewUnavailable` | WebView 不可用。 |
| `navigationInterrupted` | 页面跳转导致请求中断。 |
| `navigationBlocked` | 导航被安全策略阻止。 |
| `javaScriptEvaluationFailed` | JavaScript 执行失败。 |
| `payloadTooLarge` | 消息、参数或响应体超过大小限制。 |
| `invalidMethod` | bridge 方法名非法或命中保留前缀。 |
| `untrustedPage` | 当前页面未通过信任策略。 |
| `rateLimited` | handler 调用频率超限。 |
| `invalidNonce` | nonce 缺失或不匹配。 |
| `sessionExpired` | 页面 session 已失效。 |
| `userGestureRequired` | handler 要求用户手势。 |
| `policyRejected` | 安全策略拒绝请求。 |

## 最小 HTML 示例

示例以 README 片段、测试 fixture 和可直接打开的 HTML 文件三种形式提供，保证文档、测试和浏览器示例使用同一套协议约定。

测试 fixture 位于：

```text
Tests/HybridBridgeJavaScriptTests/Fixtures/bridge-example.html
```

该 fixture 会随 `swift test` 一起校验，覆盖 Promise、callback、事件订阅、网页注册 handler、批量并发调用和敏感接口示例，避免示例协议和内置脚本漂移。

可直接浏览的最小 HTML 示例位于：

```text
Examples/MinimalHTML/index.html
```

它覆盖 H5 调 native、native RPC handler、native 调 H5、事件广播和批量并发调用的基本协议形态。

## 独立示例 App

示例 App 位于：

```text
Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj
```

它是一个独立 UIKit iOS App 工程，通过本地 Swift Package 依赖引用仓库根目录的 `HybridBridgeKit`。示例覆盖：

- iOS 13 `AppDelegate` + `SceneDelegate` 生命周期。
- 加载 bundle 内 HTML。
- 自动注入 `window.HybridBridge`。
- Promise 调原生 `device.info`。
- callback 调原生 `device.info`。
- 并发调用原生 `echo`。
- 敏感接口示例 `auth.demo`，不返回真实 token。
- 原生按钮通过 `emit(event:payload:)` 广播事件到网页。
- 原生按钮通过 `callJavaScript(method:params:)` 调用网页 `web.info` handler 并等待响应。

打开方式：

```bash
open Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj
```

命令行构建：

```bash
xcodebuild -project Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj -scheme HybridBridgeExampleApp -destination generic/platform=iOS\ Simulator build
```

## 验证

SPM 构建：

```bash
swift build
```

单元测试：

```bash
swift test
```

iOS Simulator 构建：

```bash
xcodebuild -workspace .swiftpm/xcode/package.xcworkspace -scheme HybridBridgeKit -destination generic/platform=iOS\ Simulator build
```

独立示例 App 构建：

```bash
xcodebuild -project Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj -scheme HybridBridgeExampleApp -destination generic/platform=iOS\ Simulator build
```

## 文档

DocC 入口：

```text
Sources/HybridBridgeWebKit/HybridBridgeKit.docc/HybridBridgeKit.md
```

Kiro 风格需求、设计、任务文档：

```text
.kiro/specs/hybridbridgekit/requirements.md
.kiro/specs/hybridbridgekit/design.md
.kiro/specs/hybridbridgekit/tasks.md
```

## 版本边界

第一版不包含 Objective-C API，不依赖 SwiftUI，不依赖 Combine，也不包含第三方库。示例 App 独立放在 `Examples` 目录，不作为 Swift Package target 发布。
