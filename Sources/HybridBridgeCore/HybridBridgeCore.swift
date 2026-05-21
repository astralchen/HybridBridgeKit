import Foundation

/// 桥接协议使用的 JSON 载荷类型。
///
/// `JSONValue` 用明确的枚举表达 JSON，而不是把消息载荷暴露为 `Any`，
/// 因此可以安全跨 actor、任务和 `@Sendable` 闭包传递。
///
/// 示例：
///
/// ```swift
/// let params: JSONValue = .object([
///     "name": .string("HybridBridgeKit"),
///     "retry": .bool(false),
///     "count": .number(3)
/// ])
///
/// let data = try JSONEncoder().encode(params)
/// let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
/// ```
public enum JSONValue: Sendable, Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
            return
        }

        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
            return
        }

        if let value = try? container.decode(Double.self) {
            self = .number(value)
            return
        }

        if let value = try? container.decode(String.self) {
            self = .string(value)
            return
        }

        if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
            return
        }

        if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
            return
        }

        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "无法解码 JSONValue"
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case let .string(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .bool(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }
}

/// H5 调用原生，或原生调用 H5 时使用的请求消息。
///
/// 请求在创建时就固定 `id`、`method` 和 `params`，后续响应必须使用同一个 `id`
/// 才会匹配到对应 pending request。
///
/// 示例：
///
/// ```swift
/// let request = BridgeRequest(
///     id: "hb-1",
///     method: "device.info",
///     params: .object(["platform": .string("iOS")])
/// )
/// ```
public struct BridgeRequest: Sendable, Codable, Equatable {
    public let id: String
    public let method: String
    public let params: JSONValue
    public let callbackId: String?
    public let sessionId: String?
    public let nonce: String?
    public let userGesture: Bool?

    public init(
        id: String,
        method: String,
        params: JSONValue,
        callbackId: String? = nil,
        sessionId: String? = nil,
        nonce: String? = nil,
        userGesture: Bool? = nil
    ) {
        self.id = id
        self.method = method
        self.params = params
        self.callbackId = callbackId
        self.sessionId = sessionId
        self.nonce = nonce
        self.userGesture = userGesture
    }
}

/// 桥接请求的响应消息。
///
/// 成功时填写 `result`，失败时填写 `error`。`id` 必须与请求一致，
/// 用于保证并发调用不会串线。
///
/// 示例：
///
/// ```swift
/// let response = BridgeResponse(
///     id: request.id,
///     result: .object(["ok": .bool(true)]),
///     error: nil
/// )
/// ```
public struct BridgeResponse: Sendable, Codable, Equatable {
    public let id: String
    public let result: JSONValue?
    public let error: BridgeError?
    public let sessionId: String?
    public let nonce: String?

    public init(
        id: String,
        result: JSONValue?,
        error: BridgeError?,
        sessionId: String? = nil,
        nonce: String? = nil
    ) {
        self.id = id
        self.result = result
        self.error = error
        self.sessionId = sessionId
        self.nonce = nonce
    }

    public static func invalidMessage(id: String, reason: String) -> BridgeResponse {
        BridgeResponse(
            id: id,
            result: nil,
            error: .invalidMessage(reason, details: .object(["id": .string(id)]))
        )
    }
}

/// 桥接层传输的完整消息类型。
///
/// 解码时会根据字段判断是请求还是响应：
/// 包含 `method` 时视为请求，包含 `result` 或 `error` 时视为响应。
public enum BridgeMessage: Sendable, Codable, Equatable {
    case request(BridgeRequest)
    case response(BridgeResponse)

    private enum CodingKeys: String, CodingKey {
        case id
        case method
        case params
        case callbackId
        case sessionId
        case nonce
        case userGesture
        case result
        case error
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if container.contains(.method) {
            self = .request(try BridgeRequest(from: decoder))
            return
        }

        if container.contains(.result) || container.contains(.error) {
            self = .response(try BridgeResponse(from: decoder))
            return
        }

        throw DecodingError.dataCorruptedError(
            forKey: .id,
            in: container,
            debugDescription: "无法识别桥接消息类型"
        )
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case let .request(request):
            try request.encode(to: encoder)
        case let .response(response):
            try response.encode(to: encoder)
        }
    }
}

/// 桥接协议统一错误结构。
///
/// Swift 和 JavaScript 两端都使用 `{ code, message, details }`，
/// 方便 H5、原生和日志系统用同一套错误模型处理失败。
///
/// 示例：
///
/// ```swift
/// completion(.failure(.handlerFailed(
///     "读取用户信息失败",
///     details: .object(["reason": .string("unauthorized")])
/// )))
/// ```
public struct BridgeError: Error, Sendable, Codable, Equatable {
    public enum Code: String, Sendable, Codable, Equatable {
        case invalidMessage
        case handlerNotFound
        case handlerFailed
        case requestTimedOut
        case requestCancelled
        case duplicateCompletion
        case webViewUnavailable
        case navigationInterrupted
        case navigationBlocked
        case javaScriptEvaluationFailed
        case payloadTooLarge
        case invalidMethod
        case untrustedPage
        case rateLimited
        case invalidNonce
        case sessionExpired
        case userGestureRequired
        case policyRejected
    }

    public let code: String
    public let message: String
    public let details: JSONValue?

    public init(code: Code, message: String, details: JSONValue? = nil) {
        self.code = code.rawValue
        self.message = message
        self.details = details
    }

    public init(code: String, message: String, details: JSONValue? = nil) {
        self.code = code
        self.message = message
        self.details = details
    }

    public static func invalidMessage(_ message: String, details: JSONValue? = nil) -> BridgeError {
        BridgeError(code: .invalidMessage, message: message, details: details)
    }

    public static func handlerNotFound(method: String) -> BridgeError {
        BridgeError(
            code: .handlerNotFound,
            message: "未找到原生 handler：\(method)",
            details: .object(["method": .string(method)])
        )
    }

    public static func handlerFailed(_ message: String, details: JSONValue? = nil) -> BridgeError {
        BridgeError(code: .handlerFailed, message: message, details: details)
    }

    public static func requestTimedOut(id: String) -> BridgeError {
        BridgeError(
            code: .requestTimedOut,
            message: "请求超时：\(id)",
            details: .object(["id": .string(id)])
        )
    }

    public static func requestCancelled(id: String) -> BridgeError {
        BridgeError(
            code: .requestCancelled,
            message: "请求已取消：\(id)",
            details: .object(["id": .string(id)])
        )
    }

    public static func navigationInterrupted(id: String) -> BridgeError {
        BridgeError(
            code: .navigationInterrupted,
            message: "页面导航中断请求：\(id)",
            details: .object(["id": .string(id)])
        )
    }

    public static func payloadTooLarge(kind: String, limit: Int, actual: Int) -> BridgeError {
        BridgeError(
            code: .payloadTooLarge,
            message: "\(kind) 超过大小限制",
            details: .object([
                "kind": .string(kind),
                "limit": .number(Double(limit)),
                "actual": .number(Double(actual))
            ])
        )
    }

    public static func invalidMethod(_ method: String) -> BridgeError {
        BridgeError(
            code: .invalidMethod,
            message: "非法 bridge 方法名：\(method)",
            details: .object(["method": .string(method)])
        )
    }

    public static func untrustedPage(_ origin: String) -> BridgeError {
        BridgeError(
            code: .untrustedPage,
            message: "当前页面无权调用该 bridge 接口",
            details: .object(["origin": .string(origin)])
        )
    }

    public static func rateLimited(method: String) -> BridgeError {
        BridgeError(
            code: .rateLimited,
            message: "bridge 调用频率超限：\(method)",
            details: .object(["method": .string(method)])
        )
    }

    public static func invalidNonce() -> BridgeError {
        BridgeError(code: .invalidNonce, message: "bridge nonce 无效")
    }

    public static func sessionExpired(id: String) -> BridgeError {
        BridgeError(
            code: .sessionExpired,
            message: "页面 session 已失效：\(id)",
            details: .object(["sessionId": .string(id)])
        )
    }

    public static func userGestureRequired(method: String) -> BridgeError {
        BridgeError(
            code: .userGestureRequired,
            message: "bridge 方法需要用户手势：\(method)",
            details: .object(["method": .string(method)])
        )
    }

    public static func policyRejected(reason: String) -> BridgeError {
        BridgeError(
            code: .policyRejected,
            message: "bridge 安全策略拒绝请求：\(reason)",
            details: .object(["reason": .string(reason)])
        )
    }

    public func withRequestID(_ id: String) -> BridgeError {
        if case var .object(values) = details {
            values["id"] = .string(id)
            return BridgeError(code: code, message: message, details: .object(values))
        }

        return BridgeError(
            code: code,
            message: message,
            details: .object(["id": .string(id)])
        )
    }
}

/// 页面信任策略。
///
/// 该策略只基于 URL 做确定性判断，不访问 WebKit 对象，因此可以在 Core 层独立测试。
public struct HybridBridgePageTrustPolicy: Sendable, Codable, Equatable {
    public var allowedSchemes: Set<String>
    public var exactHosts: Set<String>
    public var hostSuffixes: Set<String>
    public var pathPrefixes: Set<String>
    public var allowsLocalhost: Bool
    public var allowsFileURLs: Bool

    public init(
        allowedSchemes: Set<String> = ["https"],
        exactHosts: Set<String> = [],
        hostSuffixes: Set<String> = [],
        pathPrefixes: Set<String> = ["/"],
        allowsLocalhost: Bool = false,
        allowsFileURLs: Bool = false
    ) {
        self.allowedSchemes = Set(allowedSchemes.map { $0.lowercased() })
        self.exactHosts = Set(exactHosts.map { $0.lowercased() })
        self.hostSuffixes = Set(hostSuffixes.map { $0.lowercased() })
        self.pathPrefixes = pathPrefixes.isEmpty ? ["/"] : pathPrefixes
        self.allowsLocalhost = allowsLocalhost
        self.allowsFileURLs = allowsFileURLs
    }

    public func evaluate(_ url: URL?) -> Bool {
        guard let url,
              let scheme = url.scheme?.lowercased() else {
            return false
        }

        if scheme == "file" {
            return allowsFileURLs
        }

        guard allowedSchemes.contains(scheme) else {
            return false
        }

        let host = url.host?.lowercased() ?? ""
        if allowsLocalhost && (host == "localhost" || host == "127.0.0.1" || host == "::1") {
            return true
        }

        let hostMatches = exactHosts.contains(host) ||
            hostSuffixes.contains { suffix in
                host == suffix || host.hasSuffix("." + suffix)
            }

        guard hostMatches else {
            return false
        }

        let path = url.path.isEmpty ? "/" : url.path
        return pathPrefixes.contains { prefix in
            path.hasPrefix(prefix)
        }
    }
}

/// 单个 handler 的安全策略。
public struct HybridBridgeHandlerPolicy: Sendable, Codable, Equatable {
    public var trustPolicy: HybridBridgePageTrustPolicy?
    public var requiresTrustedPage: Bool
    public var maxParamsBytes: Int?
    public var maxResponseBytes: Int?
    public var requiresUserGesture: Bool
    public var rateLimitPolicy: HybridBridgeRateLimitPolicy?
    public var requiresNonce: Bool
    public var isSensitive: Bool

    public init(
        trustPolicy: HybridBridgePageTrustPolicy? = nil,
        requiresTrustedPage: Bool = false,
        maxParamsBytes: Int? = nil,
        maxResponseBytes: Int? = nil,
        requiresUserGesture: Bool = false,
        rateLimitPolicy: HybridBridgeRateLimitPolicy? = nil,
        requiresNonce: Bool = false,
        isSensitive: Bool = false
    ) {
        self.trustPolicy = trustPolicy
        self.requiresTrustedPage = requiresTrustedPage
        self.maxParamsBytes = maxParamsBytes
        self.maxResponseBytes = maxResponseBytes
        self.requiresUserGesture = requiresUserGesture
        self.rateLimitPolicy = rateLimitPolicy
        self.requiresNonce = requiresNonce
        self.isSensitive = isSensitive
    }

    public static func sensitive(
        trustPolicy: HybridBridgePageTrustPolicy? = nil,
        maxParamsBytes: Int = 4_096,
        maxResponseBytes: Int = 8_192,
        rateLimitPolicy: HybridBridgeRateLimitPolicy? = HybridBridgeRateLimitPolicy(maxCalls: 10, interval: 60)
    ) -> HybridBridgeHandlerPolicy {
        let hardenedTrustPolicy = trustPolicy.map { policy in
            HybridBridgePageTrustPolicy(
                allowedSchemes: policy.allowedSchemes,
                exactHosts: policy.exactHosts,
                hostSuffixes: policy.hostSuffixes,
                pathPrefixes: policy.pathPrefixes,
                allowsLocalhost: false,
                allowsFileURLs: false
            )
        }

        return HybridBridgeHandlerPolicy(
            trustPolicy: hardenedTrustPolicy,
            requiresTrustedPage: true,
            maxParamsBytes: maxParamsBytes,
            maxResponseBytes: maxResponseBytes,
            requiresUserGesture: false,
            rateLimitPolicy: rateLimitPolicy,
            requiresNonce: true,
            isSensitive: true
        )
    }

    public func merged(withDefault defaultPolicy: HybridBridgeHandlerPolicy) -> HybridBridgeHandlerPolicy {
        HybridBridgeHandlerPolicy(
            trustPolicy: trustPolicy ?? defaultPolicy.trustPolicy,
            requiresTrustedPage: requiresTrustedPage || defaultPolicy.requiresTrustedPage,
            maxParamsBytes: maxParamsBytes ?? defaultPolicy.maxParamsBytes,
            maxResponseBytes: maxResponseBytes ?? defaultPolicy.maxResponseBytes,
            requiresUserGesture: requiresUserGesture || defaultPolicy.requiresUserGesture,
            rateLimitPolicy: rateLimitPolicy ?? defaultPolicy.rateLimitPolicy,
            requiresNonce: requiresNonce || defaultPolicy.requiresNonce,
            isSensitive: isSensitive || defaultPolicy.isSensitive
        )
    }
}

/// handler 调用频率限制策略。
public struct HybridBridgeRateLimitPolicy: Sendable, Codable, Equatable {
    public var maxCalls: Int
    public var interval: TimeInterval

    public init(maxCalls: Int, interval: TimeInterval) {
        self.maxCalls = maxCalls
        self.interval = interval
    }
}

/// rate limit 检查结果。
public struct HybridBridgeRateLimitResult: Sendable, Equatable {
    public let isAllowed: Bool
    public let error: BridgeError?

    public init(isAllowed: Bool, error: BridgeError? = nil) {
        self.isAllowed = isAllowed
        self.error = error
    }
}

/// 并发安全的 handler 调用频率限制器。
public actor HybridBridgeRateLimiter {
    private struct Window: Sendable {
        var startedAt: Date
        var count: Int
    }

    private var windows: [String: Window] = [:]

    public init() {}

    public func checkAndRecord(
        handlerName: String,
        pageSessionID: String?,
        policy: HybridBridgeRateLimitPolicy,
        now: Date = Date()
    ) -> HybridBridgeRateLimitResult {
        guard policy.maxCalls > 0, policy.interval > 0 else {
            return HybridBridgeRateLimitResult(isAllowed: false, error: .rateLimited(method: handlerName))
        }

        let key = "\(handlerName)|\(pageSessionID ?? "global")"
        var window = windows[key] ?? Window(startedAt: now, count: 0)

        if now.timeIntervalSince(window.startedAt) >= policy.interval {
            window = Window(startedAt: now, count: 0)
        }

        guard window.count < policy.maxCalls else {
            windows[key] = window
            return HybridBridgeRateLimitResult(isAllowed: false, error: .rateLimited(method: handlerName))
        }

        window.count += 1
        windows[key] = window
        return HybridBridgeRateLimitResult(isAllowed: true)
    }

    public func reset(pageSessionID: String? = nil) {
        guard let pageSessionID else {
            windows.removeAll()
            return
        }
        windows = windows.filter { !$0.key.hasSuffix("|\(pageSessionID)") }
    }
}

/// handler 执行时可用的请求上下文。
public struct BridgeRequestContext: Sendable, Codable, Equatable {
    public var url: URL?
    public var origin: String?
    public var isMainFrame: Bool
    public var pageSessionID: String?
    public var isTrustedPage: Bool
    public var userGesture: Bool
    public var nonce: String?
    public var isNonceValid: Bool

    public init(
        url: URL? = nil,
        origin: String? = nil,
        isMainFrame: Bool = true,
        pageSessionID: String? = nil,
        isTrustedPage: Bool = false,
        userGesture: Bool = false,
        nonce: String? = nil,
        isNonceValid: Bool = false
    ) {
        self.url = url
        self.origin = origin
        self.isMainFrame = isMainFrame
        self.pageSessionID = pageSessionID
        self.isTrustedPage = isTrustedPage
        self.userGesture = userGesture
        self.nonce = nonce
        self.isNonceValid = isNonceValid
    }
}

/// nonce 校验模式。
public enum HybridBridgeNonceMode: String, Sendable, Codable, Equatable {
    case disabled
    case enabled
    case requiredForSensitiveHandlers
}

/// bridge 方法名校验器。
///
/// 默认只允许字母、数字、点、下划线和短横线，最大长度 80，并拒绝内部保留前缀。
public struct HybridBridgeMethodValidator: Sendable, Codable, Equatable {
    public var maxLength: Int
    public var reservedMethodPrefixes: Set<String>
    public var allowedMethodPattern: String

    public init(
        maxLength: Int = 80,
        reservedMethodPrefixes: Set<String> = ["__HybridBridge", "webkit.", "internal."],
        allowedMethodPattern: String = "^[A-Za-z0-9._-]{1,80}$"
    ) {
        self.maxLength = maxLength
        self.reservedMethodPrefixes = reservedMethodPrefixes
        self.allowedMethodPattern = allowedMethodPattern
    }

    public func validate(_ method: String) -> BridgeError? {
        guard !method.isEmpty, method.count <= maxLength else {
            return .invalidMethod(method)
        }

        if reservedMethodPrefixes.contains(where: { method.hasPrefix($0) }) {
            return .invalidMethod(method)
        }

        let isAllowed = method.unicodeScalars.allSatisfy { scalar in
            ("a"..."z").contains(Character(scalar)) ||
                ("A"..."Z").contains(Character(scalar)) ||
                ("0"..."9").contains(Character(scalar)) ||
                scalar == "." ||
                scalar == "_" ||
                scalar == "-"
        }

        return isAllowed ? nil : .invalidMethod(method)
    }
}

/// JSON payload 字节大小工具。
public enum HybridBridgePayloadSizer: Sendable {
    public static func encodedByteCount(_ value: JSONValue) throws -> Int {
        try JSONEncoder().encode(value).count
    }

    public static func validate(_ value: JSONValue, kind: String, maxBytes: Int?) -> BridgeError? {
        guard let maxBytes else {
            return nil
        }

        do {
            let actual = try encodedByteCount(value)
            return actual > maxBytes
                ? .payloadTooLarge(kind: kind, limit: maxBytes, actual: actual)
                : nil
        } catch {
            return .invalidMessage("无法编码 \(kind) payload")
        }
    }
}

/// 闭包形式的原生 handler，适合 iOS 13 项目和 callback 风格代码。
///
/// handler 和 completion 都是 `@Sendable`，可以被 actor 安全保存和跨任务调用。
/// completion 允许从任意线程触发，路由层会保证一次请求只产生一个最终响应。
///
/// 示例：
///
/// ```swift
/// webView.register(name: "device.info") { request, completion in
///     completion(.success(.object([
///         "system": .string("iOS"),
///         "params": request.params
///     ])))
/// }
/// ```
public typealias BridgeHandler =
    @Sendable (BridgeRequest, @escaping @Sendable (Result<JSONValue, BridgeError>) -> Void) -> Void

/// async/await 形式的原生 handler，适合 Swift 6 并发代码。
///
/// 抛出 `BridgeError` 时会原样返回给 H5；抛出其他错误时会转为 `handlerFailed`。
///
/// 示例：
///
/// ```swift
/// webView.registerAsync(name: "settings.read") { request in
///     .object(["theme": .string("dark")])
/// }
/// ```
public typealias AsyncBridgeHandler =
    @Sendable (BridgeRequest) async throws -> JSONValue

/// 可读取请求上下文的闭包 handler。
public typealias ContextBridgeHandler =
    @Sendable (BridgeRequest, BridgeRequestContext, @escaping @Sendable (Result<JSONValue, BridgeError>) -> Void) -> Void

/// 可读取请求上下文的 async handler。
public typealias AsyncContextBridgeHandler =
    @Sendable (BridgeRequest, BridgeRequestContext) async throws -> JSONValue

/// 并发安全的请求 id 生成器。
///
/// `RequestIDGenerator` 是 actor，适合被多个任务同时调用。
public actor RequestIDGenerator {
    private var nextValue: UInt64 = 0

    public init() {}

    public func nextID(prefix: String = "hb") -> String {
        nextValue += 1
        return "\(prefix)-\(nextValue)"
    }
}

/// 管理 pending request 的 actor。
///
/// 每个请求只允许被成功、失败、超时或取消中的一种结果完成一次。
/// 后到结果会返回 `false`，调用方可以据此记录 late response。
///
/// 示例：
///
/// ```swift
/// let store = PendingRequestStore()
/// await store.insert(id: "hb-1", timeout: 5) { result in
///     // 这里最多只会被调用一次。
/// }
/// let didComplete = await store.complete(id: "hb-1", result: .success(.null))
/// ```
public actor PendingRequestStore {
    public typealias Completion = @Sendable (Result<JSONValue, BridgeError>) -> Void

    private struct PendingRequest: Sendable {
        let completion: Completion
        let timeoutTask: Task<Void, Never>?
    }

    private var pendingRequests: [String: PendingRequest] = [:]

    public init() {}

    public var pendingCount: Int {
        pendingRequests.count
    }

    public func insert(
        id: String,
        timeout: TimeInterval? = nil,
        completion: @escaping Completion
    ) {
        pendingRequests[id]?.timeoutTask?.cancel()

        let timeoutTask = makeTimeoutTask(id: id, timeout: timeout)
        pendingRequests[id] = PendingRequest(
            completion: completion,
            timeoutTask: timeoutTask
        )
    }

    @discardableResult
    public func complete(id: String, result: Result<JSONValue, BridgeError>) -> Bool {
        guard let pendingRequest = pendingRequests.removeValue(forKey: id) else {
            return false
        }
        pendingRequest.timeoutTask?.cancel()
        pendingRequest.completion(result)
        return true
    }

    @discardableResult
    public func cancel(id: String, error: BridgeError) -> Bool {
        complete(id: id, result: .failure(error.withRequestID(id)))
    }

    @discardableResult
    public func cancelAll(error: BridgeError) -> Int {
        let current = pendingRequests
        pendingRequests.removeAll()
        for (id, pendingRequest) in current {
            pendingRequest.timeoutTask?.cancel()
            pendingRequest.completion(.failure(error.withRequestID(id)))
        }
        return current.count
    }

    private func makeTimeoutTask(id: String, timeout: TimeInterval?) -> Task<Void, Never>? {
        guard let timeout else {
            return nil
        }

        let nanoseconds = UInt64(max(timeout, 0) * 1_000_000_000)
        return Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: nanoseconds)
            } catch {
                return
            }
            await self?.complete(
                id: id,
                result: .failure(.requestTimedOut(id: id))
            )
        }
    }
}

/// 原生调用网页时使用的回调管理器。
///
/// 它负责生成请求 id、登记 pending completion、按响应 id 完成请求，
/// 并在超时、取消和导航中断时清理状态。
///
/// 示例：
///
/// ```swift
/// let manager = BridgeCallbackManager()
/// let request = await manager.makeRequest(
///     method: "web.info",
///     params: .null,
///     timeout: 10
/// ) { result in
///     // 处理网页响应。
/// }
/// ```
public actor BridgeCallbackManager {
    private let idGenerator: RequestIDGenerator
    private let pendingRequests: PendingRequestStore

    public init(
        idGenerator: RequestIDGenerator = RequestIDGenerator(),
        pendingRequests: PendingRequestStore = PendingRequestStore()
    ) {
        self.idGenerator = idGenerator
        self.pendingRequests = pendingRequests
    }

    public var pendingCount: Int {
        get async {
            await pendingRequests.pendingCount
        }
    }

    public func makeRequest(
        method: String,
        params: JSONValue,
        callbackId: String? = nil,
        sessionId: String? = nil,
        nonce: String? = nil,
        timeout: TimeInterval? = nil,
        completion: @escaping PendingRequestStore.Completion
    ) async -> BridgeRequest {
        let id = await idGenerator.nextID()
        await pendingRequests.insert(
            id: id,
            timeout: timeout,
            completion: completion
        )
        return BridgeRequest(
            id: id,
            method: method,
            params: params,
            callbackId: callbackId,
            sessionId: sessionId,
            nonce: nonce
        )
    }

    @discardableResult
    public func complete(_ response: BridgeResponse) async -> Bool {
        if let error = response.error {
            return await pendingRequests.complete(id: response.id, result: .failure(error))
        }

        return await pendingRequests.complete(
            id: response.id,
            result: .success(response.result ?? .null)
        )
    }

    @discardableResult
    public func cancel(id: String, error: BridgeError) async -> Bool {
        await pendingRequests.cancel(id: id, error: error)
    }

    @discardableResult
    public func cancelAll(error: BridgeError) async -> Int {
        await pendingRequests.cancelAll(error: error)
    }
}

/// 原生 handler 路由表。
///
/// `BridgeRouter` 是 actor，注册、移除和派发都不会产生数据竞争。
/// 请求进入时会捕获当前 handler 快照，因此注册/移除与派发并发发生时行为确定。
///
/// 示例：
///
/// ```swift
/// let router = BridgeRouter()
/// await router.registerAsync(name: "echo") { request in
///     request.params
/// }
/// let response = await router.dispatch(
///     BridgeRequest(id: "hb-1", method: "echo", params: .string("hello"))
/// )
/// ```
public actor BridgeRouter {
    private enum RegisteredHandler: Sendable {
        case closure(BridgeHandler)
        case async(AsyncBridgeHandler)
        case contextClosure(ContextBridgeHandler)
        case contextAsync(AsyncContextBridgeHandler)
    }

    private struct RegisteredRoute: Sendable {
        let handler: RegisteredHandler
        let policy: HybridBridgeHandlerPolicy?
    }

    private var handlers: [String: RegisteredRoute] = [:]

    public init() {}

    @discardableResult
    public func register(name: String, handler: @escaping BridgeHandler) -> Bool {
        register(name: name, policy: nil, handler: handler)
    }

    @discardableResult
    public func register(
        name: String,
        policy: HybridBridgeHandlerPolicy?,
        handler: @escaping BridgeHandler
    ) -> Bool {
        let didOverride = handlers[name] != nil
        handlers[name] = RegisteredRoute(handler: .closure(handler), policy: policy)
        return didOverride
    }

    @discardableResult
    public func registerAsync(name: String, handler: @escaping AsyncBridgeHandler) -> Bool {
        registerAsync(name: name, policy: nil, handler: handler)
    }

    @discardableResult
    public func registerAsync(
        name: String,
        policy: HybridBridgeHandlerPolicy?,
        handler: @escaping AsyncBridgeHandler
    ) -> Bool {
        let didOverride = handlers[name] != nil
        handlers[name] = RegisteredRoute(handler: .async(handler), policy: policy)
        return didOverride
    }

    @discardableResult
    public func registerContext(
        name: String,
        policy: HybridBridgeHandlerPolicy? = nil,
        handler: @escaping ContextBridgeHandler
    ) -> Bool {
        let didOverride = handlers[name] != nil
        handlers[name] = RegisteredRoute(handler: .contextClosure(handler), policy: policy)
        return didOverride
    }

    @discardableResult
    public func registerAsyncContext(
        name: String,
        policy: HybridBridgeHandlerPolicy? = nil,
        handler: @escaping AsyncContextBridgeHandler
    ) -> Bool {
        let didOverride = handlers[name] != nil
        handlers[name] = RegisteredRoute(handler: .contextAsync(handler), policy: policy)
        return didOverride
    }

    public func unregister(name: String) {
        handlers.removeValue(forKey: name)
    }

    public func policy(for name: String) -> HybridBridgeHandlerPolicy? {
        handlers[name]?.policy
    }

    public func dispatch(
        _ request: BridgeRequest,
        context: BridgeRequestContext? = nil,
        defaultPolicy: HybridBridgeHandlerPolicy = HybridBridgeHandlerPolicy()
    ) async -> BridgeResponse {
        guard let route = handlers[request.method] else {
            return BridgeResponse(
                id: request.id,
                result: nil,
                error: .handlerNotFound(method: request.method)
            )
        }

        let effectivePolicy = route.policy?.merged(withDefault: defaultPolicy) ?? defaultPolicy
        if let error = policyRejection(for: request, context: context, policy: effectivePolicy) {
            return BridgeResponse(id: request.id, result: nil, error: error)
        }

        switch route.handler {
        case let .closure(handler):
            return await dispatchClosure(handler, request: request)
        case let .async(handler):
            do {
                let value = try await handler(request)
                return BridgeResponse(id: request.id, result: value, error: nil)
            } catch let error as BridgeError {
                return BridgeResponse(id: request.id, result: nil, error: error)
            } catch {
                return BridgeResponse(
                    id: request.id,
                    result: nil,
                    error: .handlerFailed(String(describing: error))
                )
            }
        case let .contextClosure(handler):
            return await dispatchContextClosure(handler, request: request, context: context ?? BridgeRequestContext())
        case let .contextAsync(handler):
            do {
                let value = try await handler(request, context ?? BridgeRequestContext())
                return BridgeResponse(id: request.id, result: value, error: nil)
            } catch let error as BridgeError {
                return BridgeResponse(id: request.id, result: nil, error: error)
            } catch {
                return BridgeResponse(
                    id: request.id,
                    result: nil,
                    error: .handlerFailed(String(describing: error))
                )
            }
        }
    }

    private nonisolated func policyRejection(
        for request: BridgeRequest,
        context: BridgeRequestContext?,
        policy: HybridBridgeHandlerPolicy
    ) -> BridgeError? {
        if let error = HybridBridgePayloadSizer.validate(
            request.params,
            kind: "params",
            maxBytes: policy.maxParamsBytes
        ) {
            return error
        }

        if policy.requiresTrustedPage {
            let trustedByContext = context?.isTrustedPage ?? false
            let trustedByPolicy = policy.trustPolicy?.evaluate(context?.url) ?? false
            guard trustedByContext || trustedByPolicy else {
                return .untrustedPage(context?.origin ?? "unknown")
            }
        } else if let trustPolicy = policy.trustPolicy,
                  let url = context?.url,
                  !trustPolicy.evaluate(url) {
            return .untrustedPage(context?.origin ?? url.absoluteString)
        }

        if policy.requiresUserGesture, context?.userGesture != true {
            return .userGestureRequired(method: request.method)
        }

        if policy.requiresNonce, context?.isNonceValid != true {
            return .invalidNonce()
        }

        return nil
    }

    private nonisolated func dispatchClosure(
        _ handler: BridgeHandler,
        request: BridgeRequest
    ) async -> BridgeResponse {
        await withCheckedContinuation { continuation in
            let gate = OneShotGate<BridgeResponse>()
            handler(request) { result in
                let response: BridgeResponse
                switch result {
                case let .success(value):
                    response = BridgeResponse(id: request.id, result: value, error: nil)
                case let .failure(error):
                    response = BridgeResponse(id: request.id, result: nil, error: error)
                }

                if gate.tryComplete() {
                    continuation.resume(returning: response)
                }
            }
        }
    }

    private nonisolated func dispatchContextClosure(
        _ handler: ContextBridgeHandler,
        request: BridgeRequest,
        context: BridgeRequestContext
    ) async -> BridgeResponse {
        await withCheckedContinuation { continuation in
            let gate = OneShotGate<BridgeResponse>()
            handler(request, context) { result in
                let response: BridgeResponse
                switch result {
                case let .success(value):
                    response = BridgeResponse(id: request.id, result: value, error: nil)
                case let .failure(error):
                    response = BridgeResponse(id: request.id, result: nil, error: error)
                }

                if gate.tryComplete() {
                    continuation.resume(returning: response)
                }
            }
        }
    }
}

private final class OneShotGate<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func tryComplete() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard !completed else {
            return false
        }
        completed = true
        return true
    }
}
