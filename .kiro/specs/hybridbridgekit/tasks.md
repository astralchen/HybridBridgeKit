# 任务：HybridBridgeKit

## 实现任务

- [x] 0. 创建 Kiro 规格文件
  - 创建 `.kiro/specs/hybridbridgekit/requirements.md`
  - 创建 `.kiro/specs/hybridbridgekit/design.md`
  - 创建 `.kiro/specs/hybridbridgekit/tasks.md`
  - _关联需求：R6_

- [x] 1. 建立 Swift Package 基础结构
  - 创建 Swift tools 6.0 的 `Package.swift`
  - 声明 `.iOS(.v13)` 平台支持
  - 声明 Swift 6 语言模式和严格并发检查配置
  - 添加 library target：`HybridBridgeCore`、`HybridBridgeJavaScript`、`HybridBridgeWebKit`
  - 为每个模块添加对应 test target
  - _关联需求：R1, R2_

- [x] 2. 添加 Core 层失败测试
  - 测试 `JSONValue` 对 string、number、bool、array、object 和 null 的 Codable 往返
  - 测试 `JSONValue` 作为 `Sendable` 跨任务传递
  - 测试 request 和 response 解码
  - 测试闭包 handler 注册与分发
  - 测试 async handler 注册与分发
  - 测试未知 handler 返回 `handlerNotFound`
  - 测试并发请求的响应 id 不串线
  - 测试超时和成功响应竞态时只完成一次
  - _关联需求：R1, R3_

- [x] 3. 实现 Core 消息模型
  - 实现 `JSONValue: Sendable, Codable, Equatable`
  - 实现 `BridgeRequest: Sendable, Codable, Equatable`
  - 实现 `BridgeResponse: Sendable, Codable, Equatable`
  - 实现 `BridgeError: Error, Sendable, Codable, Equatable`
  - 添加稳定错误 code helper
  - _关联需求：R1, R3_

- [x] 4. 实现 Core handler 注册表
  - 实现 `BridgeHandler` 和 `AsyncBridgeHandler`，并声明为 `@Sendable`
  - 实现并发安全的 register、registerAsync、unregister 和 lookup 行为
  - 确保请求执行前捕获 handler 快照
  - 确保重复注册时覆盖行为确定
  - _关联需求：R1, R3_

- [x] 5. 实现 Core 请求协调
  - 实现无数据竞争的 request id 生成
  - 实现 pending request 存储
  - 实现 exactly-once 完成语义
  - 实现超时取消
  - 实现取消、导航中断和销毁时的清理逻辑
  - _关联需求：R1, R3_

- [x] 6. 添加 JavaScript bridge 协议测试
  - 验证 source 包含 `window.HybridBridge`
  - 验证 Promise 调用路径存在
  - 验证 callback 风格调用路径存在
  - 验证事件订阅路径存在
  - 验证 malformed response 处理有保护
  - 验证重复响应会被忽略
  - _关联需求：R4_

- [x] 7. 实现 JavaScript bridge source
  - 添加 `HybridBridgeJavaScript.source`
  - 实现 `call(name, params)` Promise API
  - 实现 `call(name, params, callback)` 兼容 API
  - 实现 `on(event, handler)` 事件订阅 API
  - 实现按 request id 分发原生响应
  - 实现 malformed response 的安全 reject
  - _关联需求：R4_

- [x] 8. 添加 WebKit 配置测试
  - 测试默认配置值
  - 测试 allowed host 导航决策
  - 测试 blocked scheme 导航决策
  - 测试 JavaScript 注入配置
  - 测试 cookie 和 user agent 模型满足 Sendable
  - 测试弱引用 script message proxy 不强持有 delegate
  - _关联需求：R1, R2, R5_

- [x] 9. 实现 WebKit 配置模型
  - 实现 `HybridBridgeConfiguration: Sendable`
  - 实现 `HybridBridgeCookie: Sendable`
  - 实现 `HybridBridgeUserScript: Sendable`
  - 实现导航策略评估器
  - 实现 payload 脱敏日志
  - _关联需求：R1, R2, R5_

- [x] 10. 实现 WebKit 容器
  - 实现 `@MainActor HybridBridgeWebView`
  - 实现 `@MainActor HybridBridgeViewController`
  - 配置 `WKWebViewConfiguration` 和 `WKUserContentController`
  - 自动注入内置 JavaScript source
  - 添加弱引用 message handler proxy
  - 添加原生 handler 注册到 Core 的转发
  - 添加原生调网页的 `callJavaScript` 和 `emit` API
  - 添加释放时对 handler、观察者和 pending callback 的清理
  - _关联需求：R1, R2, R5_

- [x] 11. 添加文档和示例
  - 创建 `README.md`
  - 说明 SwiftPM 安装方式
  - 说明 Swift handler 注册快速开始
  - 说明 Promise、callback 和事件 JavaScript 用法
  - 说明并发安全保证和 `Sendable` 约束
  - 说明 host、scheme、日志和 payload 相关安全建议
  - 添加最小 HTML bridge 示例
  - 添加 DocC 文档，说明 public API、错误、线程模型和网页协议
  - _关联需求：R6_

- [x] 12. 添加 CI workflow
  - 创建 macOS CI workflow
  - 执行 `swift build`
  - 执行 `swift test`
  - 将 simulator 构建验证作为可选本地检查写入文档
  - _关联需求：R6_

- [x] 13. 执行最终验证
  - 运行 `swift build`
  - 运行 `swift test`
  - 本机可用时运行 iOS Simulator `xcodebuild` 验证
  - 更新本任务列表，将已完成任务标记为完成
  - _关联需求：R1, R2, R3, R4, R5, R6_

- [x] 14. 添加独立示例 App
  - 创建 `Examples/HybridBridgeExampleApp/HybridBridgeExampleApp.xcodeproj`
  - 创建 UIKit 示例 App 源码，不使用 SwiftUI
  - 通过本地 Swift Package 依赖引用根目录 `HybridBridgeKit`
  - 加载 bundle 内 HTML 页面
  - 注册 `device.info` 和 `echo` 原生 handler
  - 添加原生按钮，通过 `emit(event:payload:)` 广播事件给网页
  - 使用 `xcodebuild` 验证示例 App 可构建
  - _关联需求：R7_

- [x] 15. 强化 HybridBridgeWebKit 生产能力
  - 暴露 `HybridBridgeLoadingState` 并在导航生命周期中更新加载状态
  - 将 `HybridBridgeCookie` 转换为 `HTTPCookie` 并写入 `WKHTTPCookieStore`
  - 将 `WeakScriptMessageHandler` 纳入 `@MainActor` 边界并保持弱引用 delegate
  - 配置 `WKNavigationDelegate` 和 `WKUIDelegate`
  - 增加导航、消息、响应、cookie、加载状态和生命周期调试日志，默认关闭且 payload 脱敏
  - 释放时移除 script message handler 和 user scripts
  - 增加 WebKit 单元测试覆盖 cookie、UA、加载状态和日志行为
  - _关联需求：R1, R5_

- [x] 16. 强化 HybridBridgeCore 消息与回调协调
  - 增加 `BridgeMessage`，统一表示 request 与 response 协议
  - 保持消息字段覆盖 `id`、`method`、`params`、`callbackId`、`result`、`error`
  - 为 `PendingRequestStore` 增加可选超时任务，超时后自动返回 `requestTimedOut`
  - 完成、取消、取消全部和超时路径均清理 pending 并取消超时任务
  - 增加 `BridgeCallbackManager`，统一 request id 生成、请求创建、回调挂起、响应完成和取消
  - 增加并发竞态测试，覆盖多线程完成、取消和超时只触发一次 completion
  - _关联需求：R1, R3_

- [x] 17. 强化 JavaScript bridge 与 WebKit 自动注入协议一致性
  - 增加 `HybridBridgeJavaScript.makeSource(timeoutMilliseconds:)`
  - 保持 `HybridBridgeJavaScript.source` 使用同一个源码生成器导出默认 30000ms 版本
  - 验证 Promise RPC、callbackId、事件监听、超时和重复响应保护源码路径
  - WebKit 自动注入脚本改为使用 `HybridBridgeConfiguration.timeout`
  - 增加 WebKit 单元测试确认 user script 使用配置后的 timeout
  - 更新 README、DocC 和设计文档，说明 H5 手动引入与原生自动注入协议一致
  - _关联需求：R4, R5, R6_

- [x] 18. 实现 native-to-web `callJavaScript` exactly-once 响应匹配
  - `callJavaScript(method:params:)` 为每个请求创建独立 request id 和 pending completion
  - JavaScript 增加 `window.HybridBridge.register(name, handler)`，支持网页注册可被原生调用的 RPC handler
  - JavaScript 增加 `window.__HybridBridgeCallFromNative(request)` 固定入口，不执行消息体中的动态 JS
  - JavaScript handler 成功、失败和缺失时均通过同一 `BridgeResponse` 协议回传原生
  - WebKit script message handler 支持同时接收网页请求和网页响应，并按 `BridgeMessage` 路由
  - 页面开始导航时取消所有 native-to-web pending request，错误为 `navigationInterrupted`
  - WebView 释放时取消所有 native-to-web pending request，错误为 `webViewUnavailable`
  - 超时后清理 pending，后到响应被忽略并记录 debug 日志
  - 增加 1000 个并发 native-to-web request/response 压力测试，验证无重复回调、无错配响应、无 pending 泄漏
  - 增加 handler 快照测试，验证 unregister 不影响已开始执行的请求
  - 更新 README、DocC、最小 HTML 示例和独立示例 App
  - _关联需求：R1, R3, R4, R5, R6, R7_

- [x] 19. 补齐 Public API handler 覆盖日志
  - `BridgeRouter.register` 和 `registerAsync` 返回是否覆盖既有 handler
  - `HybridBridgeWebView.register` 和 `registerAsync` 在 debug 模式记录 `handlerOverridden`
  - 新增单元测试覆盖覆盖状态与脱敏 debug 日志
  - 更新 README、DocC 和 Kiro 需求/设计文档
  - _关联需求：R3, R5, R6_

- [x] 20. 强化生产级可观测性与格式错误响应
  - `HybridBridgeLogger` 增加 handler 注册/移除、调用开始、响应接收、超时和取消事件
  - `BridgeResponse.invalidMessage(id:reason:)` 返回统一 `{ code, message, details }` 错误结构
  - 格式错误但带 `id` 的 WebKit 消息会通过固定 bridge 方法返回明确错误
  - `cancel` 和 `cancelAll` 为错误 details 写入具体 request id，便于 debug 追踪
  - 新增单元测试覆盖日志事件、invalidMessage 响应和批量取消 details
  - _关联需求：R3, R5, R6_

- [x] 21. 添加安全策略模型失败测试
  - 测试 `HybridBridgePageTrustPolicy` 对 scheme、精确 host、host 后缀、path 前缀、localhost 和 file URL 的评估结果
  - 测试 `HybridBridgeHandlerPolicy` 的默认值、敏感接口默认值和全局/局部策略合并结果
  - 测试 `HybridBridgeRateLimitPolicy` 在时间窗口内允许、拒绝和窗口重置行为
  - 测试新增错误 code：`payloadTooLarge`、`invalidMethod`、`untrustedPage`、`rateLimited`、`invalidNonce`、`sessionExpired`、`userGestureRequired`、`policyRejected`
  - _关联需求：R8_

- [x] 22. 实现 Core 安全策略模型
  - 实现 `HybridBridgePageTrustPolicy: Sendable, Codable, Equatable`
  - 实现 `HybridBridgeHandlerPolicy: Sendable, Codable, Equatable`
  - 实现 `HybridBridgeRateLimitPolicy: Sendable, Codable, Equatable`
  - 实现 `BridgeRequestContext: Sendable, Codable, Equatable`
  - 实现 `HybridBridgeNonceMode: Sendable, Codable, Equatable`
  - 为 `BridgeError.Code` 增加安全相关错误码和 helper
  - _关联需求：R1, R8_

- [x] 23. 添加方法名与 payload 限制测试
  - 测试默认方法名规则允许 `device.info`、`auth-token`、`user_profile`
  - 测试空方法名、过长方法名、非法字符和保留前缀返回 `invalidMethod`
  - 测试完整消息体超过 `maxMessageBytes` 时返回 `payloadTooLarge`
  - 测试请求参数超过 handler `maxParamsBytes` 时不执行业务 handler
  - 测试响应超过 handler `maxResponseBytes` 时返回 `payloadTooLarge`
  - _关联需求：R8_

- [x] 24. 实现方法名与 payload 安全校验
  - 在配置中增加 `maxMessageBytes`、`allowedMethodPattern` 和 `reservedMethodPrefixes`
  - 增加方法名校验器，默认允许安全字符集和最大 80 字符长度
  - 增加 JSON 编码字节数计算工具，避免使用字符串拼接估算大小
  - 在 H5 到原生请求、原生到 H5 响应路径应用 payload 大小限制
  - 所有拒绝路径返回统一 `{ code, message, details }`
  - _关联需求：R1, R3, R5, R8_

- [x] 25. 添加 handler 级策略注册测试
  - 测试普通 `register` 和 `registerAsync` 保持向后兼容
  - 测试带 `policy` 的注册 API 能保存并应用 handler 级策略
  - 测试敏感 handler 默认要求可信页面、nonce、更严格 payload 限制和脱敏日志
  - 测试未通过 trust policy 时不执行业务 handler，并返回 `untrustedPage`
  - 测试全局默认策略和 handler 局部策略合并行为确定
  - _关联需求：R3, R5, R8_

- [x] 26. 实现 handler 级安全策略注册 API
  - 为 Core 注册表保存 handler 与 `HybridBridgeHandlerPolicy`
  - 为 WebKit 增加 `register(name:policy:handler:)` 和 `registerAsync(name:policy:handler:)`
  - 增加 `registerSensitive` 和 `registerSensitiveAsync` 便捷 API
  - 在 dispatch 前应用 handler policy，拒绝时不进入业务 handler
  - 保持已有 `register` 和 `registerAsync` 签名不破坏
  - _关联需求：R1, R3, R5, R8_

- [x] 27. 添加请求上下文与页面信任测试
  - 测试 `BridgeRequestContext` 包含当前 URL、origin、主 frame、page session id、页面信任结果和用户手势标记
  - 测试 handler 可根据 context 做业务判断
  - 测试导航 allowlist 通过但 handler trust policy 不通过时仍拒绝敏感 handler
  - 测试 file URL、localhost 和特定 path 的策略组合
  - _关联需求：R5, R8_

- [x] 28. 实现请求上下文与页面信任注入
  - WebKit 收到消息时基于当前 `webView.url` 创建 `BridgeRequestContext`
  - 将 origin、主 frame 信息、page session id、trust policy 评估结果写入 context
  - 设计 context 兼容现有 handler API：旧 handler 不强制接收 context，新 API 可读取 context
  - 在 debug 日志中记录 trust policy 拒绝原因但不输出完整 URL 查询敏感参数
  - _关联需求：R1, R5, R8_

- [x] 29. 添加 page session 隔离测试
  - 测试主 frame 每次开始导航都会生成新的 page session id
  - 测试请求和响应绑定同一个 session id 才能完成
  - 测试旧页面迟到响应被忽略并记录 debug 日志
  - 测试导航中断、WebView 释放时清理 session、pending request 和超时任务
  - 测试 session 切换与超时、取消、响应竞态仍 exactly-once
  - _关联需求：R3, R5, R8_

- [x] 30. 实现 page session 生命周期隔离
  - 新增 page session id 生成器
  - WebKit 主 frame 导航开始时轮换 page session id
  - JavaScript 自动注入脚本携带当前 session id
  - WebKit 接收消息时校验 session id，旧 session 返回 `sessionExpired` 或忽略迟到响应
  - 清理页面切换、释放和 Web content process terminate 时的 session 状态
  - _关联需求：R1, R4, R5, R8_

- [x] 31. 添加 nonce 握手测试
  - 测试 nonce 关闭时保持当前协议兼容
  - 测试 nonce 开启时 JavaScript 消息必须携带当前 nonce
  - 测试敏感 handler 可要求 nonce，普通 handler 可按配置放行
  - 测试 nonce 缺失、错误、旧 session nonce 返回 `invalidNonce`
  - 测试重新导航后旧 nonce 失效
  - _关联需求：R4, R5, R8_

- [x] 32. 实现 nonce 握手机制
  - 配置增加 `nonceMode`
  - 每个 page session 生成独立 nonce
  - 自动注入脚本接收原生注入的 session id 和 nonce
  - H5 到原生请求和 H5 响应原生调用时都携带 nonce
  - WebKit 在路由前按配置和 handler policy 校验 nonce
  - _关联需求：R1, R4, R5, R8_

- [x] 33. 添加 rate limit 并发测试
  - 测试单 handler 在指定时间窗口内达到限制后返回 `rateLimited`
  - 测试不同 handler、不同 page session 的计数互不影响
  - 测试大量并发请求下计数准确且无数据竞争
  - 测试窗口重置后允许继续调用
  - 测试 WebView 释放和页面导航后清理临时 rate limit 状态
  - _关联需求：R1, R3, R8_

- [x] 34. 实现 rate limit actor
  - 实现并发安全的 rate limit 状态 actor
  - 按 handler 名称、page session 和时间窗口计数
  - 超限时返回 `rateLimited` 并跳过业务 handler
  - 导航、释放和 session 轮换时清理临时计数
  - debug 日志记录超限事件但不记录 payload
  - _关联需求：R1, R3, R5, R8_

- [x] 35. 添加用户手势与敏感接口策略测试
  - 测试 `requiresUserGesture` 缺失时返回 `userGestureRequired`
  - 测试用户手势标记在有效时间窗口内可通过
  - 测试过期或伪造用户手势被拒绝
  - 测试 `registerSensitiveAsync` 默认组合可信页面、nonce、payload 和日志策略
  - _关联需求：R8_

- [x] 36. 实现用户手势策略与敏感接口便捷 API
  - JavaScript bridge 在调用参数或 envelope 中携带用户手势标记和时间戳
  - WebKit 校验用户手势字段和有效期
  - 敏感接口便捷 API 应默认开启可信页面、nonce、payload 限制和强制日志脱敏
  - 文档明确说明 iOS 13 无法从 WebKit 完整证明用户手势，框架只提供协议级约束
  - _关联需求：R4, R5, R8_

- [x] 37. 添加安全日志脱敏测试
  - 测试 token、cookie、Authorization header、完整 payload 不出现在 debug 日志
  - 测试页面信任失败、policy 拒绝、payload 超限、方法名非法、session 失效、rate limit 和 nonce 失败均有日志事件
  - 测试日志只保留 method、id、错误 code、字节数和脱敏 URL 摘要
  - _关联需求：R5, R8_

- [x] 38. 实现安全日志事件
  - `HybridBridgeLogEvent` 增加安全拒绝相关事件
  - URL 日志移除 query 和 fragment，避免泄漏 token
  - payload 大小、policy 名称、错误 code 进入日志，完整 payload 不进入日志
  - 敏感 handler 强制脱敏，即使 debug 开启也不打印敏感字段
  - _关联需求：R5, R8_

- [x] 39. 更新 JavaScript bridge 安全协议
  - JS envelope 增加 session id、nonce、用户手势字段和版本字段
  - 保持 Promise、callback、事件和 native-to-web RPC 兼容
  - 重复响应、旧 session 响应和 nonce 错误响应都要安全忽略或 reject
  - H5 手动引入源码与 WebKit 自动注入保持同一协议
  - _关联需求：R4, R8_

- [x] 40. 更新文档、示例和验证
  - README 增加安全策略 API、敏感 handler、token 获取替代方案、CSP 建议和迁移说明
  - DocC 增加页面信任、handler policy、session、nonce、rate limit 和错误码说明
  - 最小 HTML 示例增加 CSP meta、nonce/session 兼容说明和安全调用示例
  - 独立示例 App 增加一个敏感 handler 示例，不输出真实 token
  - 运行 `swift build`、`swift test`，可用时运行 iOS Simulator `xcodebuild`
  - _关联需求：R6, R7, R8_

- [x] 41. 固化 README、测试 fixture 和 HTML 示例交付形态
  - 新增 `Tests/HybridBridgeJavaScriptTests/Fixtures/bridge-example.html`
  - 将 fixture 加入 SwiftPM 测试资源
  - 增加测试校验 fixture 覆盖 Promise、callback、事件、native-to-web RPC、敏感接口和 CSP
  - README 明确示例以 README、测试 fixture 和 HTML 文件形式提供
  - _关联需求：R6_
