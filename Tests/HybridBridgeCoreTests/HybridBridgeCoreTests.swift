import XCTest
@testable import HybridBridgeCore

final class HybridBridgeCoreTests: XCTestCase {
    func testJSONValueCodableRoundTrip() throws {
        let value: JSONValue = .object([
            "string": .string("hello"),
            "number": .number(42),
            "bool": .bool(true),
            "array": .array([.string("a"), .null]),
            "object": .object(["nested": .string("value")]),
            "null": .null
        ])

        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)

        XCTAssertEqual(decoded, value)
    }

    func testJSONValueCanCrossTaskBoundary() async {
        let value: JSONValue = .object(["ok": .bool(true)])

        let returned = await Task.detached {
            value
        }.value

        XCTAssertEqual(returned, value)
    }

    func testRequestAndResponseDecoding() throws {
        let requestData = Data("""
        {"id":"1","method":"device.info","params":{"platform":"iOS"},"callbackId":"cb-1"}
        """.utf8)
        let responseData = Data("""
        {"id":"1","result":{"name":"phone"}}
        """.utf8)

        let request = try JSONDecoder().decode(BridgeRequest.self, from: requestData)
        let response = try JSONDecoder().decode(BridgeResponse.self, from: responseData)

        XCTAssertEqual(request.id, "1")
        XCTAssertEqual(request.method, "device.info")
        XCTAssertEqual(request.params, .object(["platform": .string("iOS")]))
        XCTAssertEqual(request.callbackId, "cb-1")
        XCTAssertEqual(response, BridgeResponse(id: "1", result: .object(["name": .string("phone")]), error: nil))
    }

    func testBridgeMessageDecodesRequestAndResponseProtocol() throws {
        let requestData = Data("""
        {"id":"1","method":"device.info","params":{"platform":"iOS"},"callbackId":"cb-1"}
        """.utf8)
        let responseData = Data("""
        {"id":"1","result":{"name":"phone"},"error":null}
        """.utf8)

        let requestMessage = try JSONDecoder().decode(BridgeMessage.self, from: requestData)
        let responseMessage = try JSONDecoder().decode(BridgeMessage.self, from: responseData)

        XCTAssertEqual(
            requestMessage,
            .request(BridgeRequest(
                id: "1",
                method: "device.info",
                params: .object(["platform": .string("iOS")]),
                callbackId: "cb-1"
            ))
        )
        XCTAssertEqual(
            responseMessage,
            .response(BridgeResponse(
                id: "1",
                result: .object(["name": .string("phone")]),
                error: nil
            ))
        )
    }

    func testClosureHandlerRegistrationAndDispatch() async throws {
        let bridge = BridgeRouter()
        await bridge.register(name: "echo") { request, completion in
            completion(.success(request.params))
        }

        let response = await bridge.dispatch(BridgeRequest(id: "1", method: "echo", params: .string("hello")))

        XCTAssertEqual(response, BridgeResponse(id: "1", result: .string("hello"), error: nil))
    }

    func testAsyncHandlerRegistrationAndDispatch() async throws {
        let bridge = BridgeRouter()
        await bridge.registerAsync(name: "asyncEcho") { request in
            request.params
        }

        let response = await bridge.dispatch(BridgeRequest(id: "2", method: "asyncEcho", params: .number(7)))

        XCTAssertEqual(response, BridgeResponse(id: "2", result: .number(7), error: nil))
    }

    func testRegisterReportsWhetherHandlerWasOverridden() async {
        let bridge = BridgeRouter()

        let firstRegistration = await bridge.register(name: "echo") { _, completion in
            completion(.success(.string("first")))
        }
        let secondRegistration = await bridge.registerAsync(name: "echo") { _ in
            .string("second")
        }

        XCTAssertFalse(firstRegistration)
        XCTAssertTrue(secondRegistration)

        let response = await bridge.dispatch(BridgeRequest(id: "1", method: "echo", params: .null))
        XCTAssertEqual(response.result, .string("second"))
    }

    func testUnknownHandlerReturnsHandlerNotFound() async {
        let bridge = BridgeRouter()

        let response = await bridge.dispatch(BridgeRequest(id: "3", method: "missing", params: .null))

        XCTAssertEqual(response.error?.code, BridgeError.Code.handlerNotFound.rawValue)
        XCTAssertNil(response.result)
    }

    func testInvalidMessageResponseUsesRequestIDAndStructuredError() {
        let response = BridgeResponse.invalidMessage(id: "bad-1", reason: "decode failed")

        XCTAssertEqual(response.id, "bad-1")
        XCTAssertNil(response.result)
        XCTAssertEqual(response.error?.code, BridgeError.Code.invalidMessage.rawValue)
        XCTAssertEqual(response.error?.details, .object(["id": .string("bad-1")]))
    }

    func testDispatchCapturesHandlerSnapshotWhenUnregisterRacesWithInFlightRequest() async {
        let bridge = BridgeRouter()
        let started = AsyncLatch()
        let gate = AsyncGate()
        await bridge.registerAsync(name: "delayed") { request in
            await started.signal()
            await gate.open()
            return request.params
        }

        let responseTask = Task {
            await bridge.dispatch(BridgeRequest(id: "snapshot", method: "delayed", params: .string("kept")))
        }

        await started.wait()
        await bridge.unregister(name: "delayed")
        await gate.release()

        let response = await responseTask.value
        XCTAssertEqual(response.result, .string("kept"))
        XCTAssertNil(response.error)
    }

    func testConcurrentRequestsKeepResponseIDsMatched() async {
        let bridge = BridgeRouter()
        await bridge.registerAsync(name: "echo") { request in
            request.params
        }

        await withTaskGroup(of: BridgeResponse.self) { group in
            for index in 0..<200 {
                group.addTask {
                    await bridge.dispatch(BridgeRequest(
                        id: "req-\(index)",
                        method: "echo",
                        params: .number(Double(index))
                    ))
                }
            }

            var responses: [String: BridgeResponse] = [:]
            for await response in group {
                responses[response.id] = response
            }

            XCTAssertEqual(responses.count, 200)
            for index in 0..<200 {
                let response = responses["req-\(index)"]
                XCTAssertEqual(response?.result, .number(Double(index)))
                XCTAssertNil(response?.error)
            }
        }
    }

    func testPendingRequestCompletesExactlyOnceWhenTimeoutRacesSuccess() async throws {
        let store = PendingRequestStore()
        let completionCount = LockedCounter()

        await store.insert(id: "1") { _ in
            completionCount.increment()
        }

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<50 {
                group.addTask {
                    await store.complete(id: "1", result: .success(.string("ok")))
                }
                group.addTask {
                    await store.complete(id: "1", result: .failure(.requestTimedOut(id: "1")))
                }
            }
        }

        let pendingCount = await store.pendingCount
        XCTAssertEqual(completionCount.value, 1)
        XCTAssertEqual(pendingCount, 0)
    }

    func testPendingRequestTimesOutAndCleansItself() async throws {
        let store = PendingRequestStore()
        let recorder = LockedResults()

        await store.insert(id: "timeout-id", timeout: 0.01) { result in
            recorder.append(result)
        }

        try await Task.sleep(nanoseconds: 80_000_000)

        let results = recorder.values
        let pendingCount = await store.pendingCount
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.failureCode, BridgeError.Code.requestTimedOut.rawValue)
        XCTAssertEqual(pendingCount, 0)
    }

    func testCancelAllAddsEachPendingRequestIDToErrorDetails() async {
        let store = PendingRequestStore()
        let recorder = LockedResponseMap()

        await store.insert(id: "first") { result in
            recorder.record(id: "first", result: result)
        }
        await store.insert(id: "second") { result in
            recorder.record(id: "second", result: result)
        }

        await store.cancelAll(error: .init(code: .navigationInterrupted, message: "页面导航中断"))

        XCTAssertEqual(recorder.values["first"]?.failureDetails, .object(["id": .string("first")]))
        XCTAssertEqual(recorder.values["second"]?.failureDetails, .object(["id": .string("second")]))
    }

    func testLateResponseAfterTimeoutIsIgnored() async throws {
        let manager = BridgeCallbackManager()
        let recorder = LockedResults()

        let request = await manager.makeRequest(
            method: "web.slow",
            params: .null,
            timeout: 0.01
        ) { result in
            recorder.append(result)
        }

        try await Task.sleep(nanoseconds: 80_000_000)

        let didCompleteLate = await manager.complete(BridgeResponse(
            id: request.id,
            result: .string("late"),
            error: nil
        ))

        XCTAssertFalse(didCompleteLate)
        XCTAssertEqual(recorder.values.count, 1)
        XCTAssertEqual(recorder.values.first?.failureCode, BridgeError.Code.requestTimedOut.rawValue)
        let pendingCount = await manager.pendingCount
        XCTAssertEqual(pendingCount, 0)
    }

    func testCallbackManagerCreatesRequestsAndCompletesMatchingResponse() async throws {
        let manager = BridgeCallbackManager()
        let recorder = LockedResults()

        let request = await manager.makeRequest(
            method: "web.echo",
            params: .string("hello"),
            callbackId: "cb-1",
            timeout: 1
        ) { result in
            recorder.append(result)
        }

        XCTAssertEqual(request.method, "web.echo")
        XCTAssertEqual(request.params, .string("hello"))
        XCTAssertEqual(request.callbackId, "cb-1")

        let didComplete = await manager.complete(BridgeResponse(id: request.id, result: .string("ok"), error: nil))
        let didCompleteDuplicate = await manager.complete(BridgeResponse(id: request.id, result: .string("late"), error: nil))

        let results = recorder.values
        let pendingCount = await manager.pendingCount
        XCTAssertTrue(didComplete)
        XCTAssertFalse(didCompleteDuplicate)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.successValue, .string("ok"))
        XCTAssertEqual(pendingCount, 0)
    }

    func testCallbackManagerMatchesOneThousandResponsesByIDWithoutLeaks() async throws {
        let manager = BridgeCallbackManager()
        let recorder = LockedResponseMap()
        var requests: [BridgeRequest] = []

        for index in 0..<1_000 {
            let request = await manager.makeRequest(
                method: "web.echo",
                params: .number(Double(index)),
                timeout: 2
            ) { result in
                recorder.record(id: "req-\(index)", result: result)
            }
            requests.append(request)
        }

        await withTaskGroup(of: Void.self) { group in
            for (index, request) in requests.reversed().enumerated() {
                group.addTask {
                    let value = 999 - index
                    _ = await manager.complete(BridgeResponse(
                        id: request.id,
                        result: .number(Double(value)),
                        error: nil
                    ))
                }
            }
        }

        let values = recorder.values
        let pendingCount = await manager.pendingCount
        XCTAssertEqual(values.count, 1_000)
        for index in 0..<1_000 {
            XCTAssertEqual(values["req-\(index)"]?.successValue, .number(Double(index)))
        }
        XCTAssertEqual(pendingCount, 0)
    }

    func testCallbackManagerIsSafeUnderConcurrentCancelCompleteAndTimeout() async throws {
        let manager = BridgeCallbackManager()
        let recorder = LockedResults()

        let request = await manager.makeRequest(
            method: "web.race",
            params: .null,
            timeout: 0.01
        ) { result in
            recorder.append(result)
        }

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<100 {
                group.addTask {
                    await manager.complete(BridgeResponse(id: request.id, result: .string("ok"), error: nil))
                }
                group.addTask {
                    await manager.cancel(id: request.id, error: .requestCancelled(id: request.id))
                }
            }
        }

        try await Task.sleep(nanoseconds: 80_000_000)

        let pendingCount = await manager.pendingCount
        XCTAssertEqual(recorder.values.count, 1)
        XCTAssertEqual(pendingCount, 0)
    }

    func testPageTrustPolicyEvaluatesSchemesHostsPathsLocalhostAndFileURLs() {
        let productionPolicy = HybridBridgePageTrustPolicy(
            allowedSchemes: ["https"],
            exactHosts: ["m.example.com"],
            hostSuffixes: ["example.org"],
            pathPrefixes: ["/app", "/account"],
            allowsLocalhost: false,
            allowsFileURLs: false
        )

        XCTAssertTrue(productionPolicy.evaluate(URL(string: "https://m.example.com/app/home")))
        XCTAssertTrue(productionPolicy.evaluate(URL(string: "https://shop.example.org/account/profile")))
        XCTAssertFalse(productionPolicy.evaluate(URL(string: "http://m.example.com/app/home")))
        XCTAssertFalse(productionPolicy.evaluate(URL(string: "https://evil.com/app/home")))
        XCTAssertFalse(productionPolicy.evaluate(URL(string: "https://m.example.com/public")))
        XCTAssertFalse(productionPolicy.evaluate(URL(string: "http://localhost/app/home")))
        XCTAssertFalse(productionPolicy.evaluate(URL(fileURLWithPath: "/tmp/index.html")))

        let debugPolicy = HybridBridgePageTrustPolicy(
            allowedSchemes: ["http", "https"],
            exactHosts: [],
            hostSuffixes: [],
            pathPrefixes: ["/"],
            allowsLocalhost: true,
            allowsFileURLs: true
        )

        XCTAssertTrue(debugPolicy.evaluate(URL(string: "http://localhost:3000")))
        XCTAssertTrue(debugPolicy.evaluate(URL(string: "http://127.0.0.1:8080")))
        XCTAssertTrue(debugPolicy.evaluate(URL(fileURLWithPath: "/tmp/index.html")))
    }

    func testHandlerPolicyMergesDefaultsAndBuildsSensitivePolicy() {
        let defaultPolicy = HybridBridgeHandlerPolicy(
            trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["example.com"]),
            requiresTrustedPage: false,
            maxParamsBytes: 8_192,
            maxResponseBytes: 16_384,
            requiresUserGesture: false,
            rateLimitPolicy: HybridBridgeRateLimitPolicy(maxCalls: 30, interval: 60),
            requiresNonce: false,
            isSensitive: false
        )
        let localPolicy = HybridBridgeHandlerPolicy(
            trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["secure.example.com"], pathPrefixes: ["/account"]),
            requiresTrustedPage: true,
            maxParamsBytes: 1_024,
            maxResponseBytes: nil,
            requiresUserGesture: true,
            rateLimitPolicy: nil,
            requiresNonce: true,
            isSensitive: true
        )

        let merged = localPolicy.merged(withDefault: defaultPolicy)

        XCTAssertEqual(merged.trustPolicy?.exactHosts, ["secure.example.com"])
        XCTAssertEqual(merged.trustPolicy?.pathPrefixes, ["/account"])
        XCTAssertTrue(merged.requiresTrustedPage)
        XCTAssertEqual(merged.maxParamsBytes, 1_024)
        XCTAssertEqual(merged.maxResponseBytes, 16_384)
        XCTAssertTrue(merged.requiresUserGesture)
        XCTAssertEqual(merged.rateLimitPolicy, HybridBridgeRateLimitPolicy(maxCalls: 30, interval: 60))
        XCTAssertTrue(merged.requiresNonce)
        XCTAssertTrue(merged.isSensitive)

        let sensitive = HybridBridgeHandlerPolicy.sensitive(
            trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["m.example.com"])
        )

        XCTAssertTrue(sensitive.requiresTrustedPage)
        XCTAssertTrue(sensitive.requiresNonce)
        XCTAssertTrue(sensitive.isSensitive)
        XCTAssertLessThanOrEqual(sensitive.maxParamsBytes ?? .max, 4_096)
        XCTAssertFalse(sensitive.trustPolicy?.allowsFileURLs ?? true)
        XCTAssertFalse(sensitive.trustPolicy?.allowsLocalhost ?? true)
    }

    func testRateLimiterAllowsRejectsAndResetsByWindow() async {
        let limiter = HybridBridgeRateLimiter()
        let policy = HybridBridgeRateLimitPolicy(maxCalls: 2, interval: 10)
        let start = Date(timeIntervalSince1970: 1_000)

        let first = await limiter.checkAndRecord(
            handlerName: "auth.token",
            pageSessionID: "session-1",
            policy: policy,
            now: start
        )
        let second = await limiter.checkAndRecord(
            handlerName: "auth.token",
            pageSessionID: "session-1",
            policy: policy,
            now: start.addingTimeInterval(1)
        )
        let third = await limiter.checkAndRecord(
            handlerName: "auth.token",
            pageSessionID: "session-1",
            policy: policy,
            now: start.addingTimeInterval(2)
        )
        let otherSession = await limiter.checkAndRecord(
            handlerName: "auth.token",
            pageSessionID: "session-2",
            policy: policy,
            now: start.addingTimeInterval(2)
        )
        let afterReset = await limiter.checkAndRecord(
            handlerName: "auth.token",
            pageSessionID: "session-1",
            policy: policy,
            now: start.addingTimeInterval(11)
        )

        XCTAssertTrue(first.isAllowed)
        XCTAssertTrue(second.isAllowed)
        XCTAssertFalse(third.isAllowed)
        XCTAssertEqual(third.error?.code, BridgeError.Code.rateLimited.rawValue)
        XCTAssertTrue(otherSession.isAllowed)
        XCTAssertTrue(afterReset.isAllowed)
    }

    func testSecurityErrorCodesAreStable() {
        XCTAssertEqual(BridgeError.payloadTooLarge(kind: "params", limit: 10, actual: 11).code, "payloadTooLarge")
        XCTAssertEqual(BridgeError.invalidMethod("bad method").code, "invalidMethod")
        XCTAssertEqual(BridgeError.untrustedPage("https://evil.com").code, "untrustedPage")
        XCTAssertEqual(BridgeError.rateLimited(method: "auth.token").code, "rateLimited")
        XCTAssertEqual(BridgeError.invalidNonce().code, "invalidNonce")
        XCTAssertEqual(BridgeError.sessionExpired(id: "old-session").code, "sessionExpired")
        XCTAssertEqual(BridgeError.userGestureRequired(method: "pay.open").code, "userGestureRequired")
        XCTAssertEqual(BridgeError.policyRejected(reason: "requiresTrustedPage").code, "policyRejected")
    }

    func testMethodValidatorAcceptsSafeNamesAndRejectsUnsafeNames() {
        let validator = HybridBridgeMethodValidator()

        XCTAssertNil(validator.validate("device.info"))
        XCTAssertNil(validator.validate("auth-token"))
        XCTAssertNil(validator.validate("user_profile"))
        XCTAssertEqual(validator.validate("")?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate("bad method")?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate("device/info")?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate(String(repeating: "a", count: 81))?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate("__HybridBridgeInternal.call")?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate("webkit.messageHandlers")?.code, BridgeError.Code.invalidMethod.rawValue)
        XCTAssertEqual(validator.validate("internal.secret")?.code, BridgeError.Code.invalidMethod.rawValue)
    }

    func testPayloadSizeValidatorUsesJSONEncodedByteCount() {
        let smallPayload: JSONValue = .object(["name": .string("ios")])
        let largePayload: JSONValue = .object(["blob": .string(String(repeating: "x", count: 128))])

        let smallSize = try? HybridBridgePayloadSizer.encodedByteCount(smallPayload)
        XCTAssertNotNil(smallSize)
        XCTAssertNil(HybridBridgePayloadSizer.validate(smallPayload, kind: "params", maxBytes: 128))

        let error = HybridBridgePayloadSizer.validate(largePayload, kind: "params", maxBytes: 32)
        XCTAssertEqual(error?.code, BridgeError.Code.payloadTooLarge.rawValue)
        let details = error?.details?.objectValue
        XCTAssertEqual(details?["kind"], JSONValue.string("params"))
        XCTAssertEqual(details?["limit"], JSONValue.number(32))
    }

    func testRouterStoresHandlerPolicyAndKeepsOriginalRegisterAPICompatible() async {
        let bridge = BridgeRouter()
        await bridge.register(name: "echo") { request, completion in
            completion(.success(request.params))
        }
        await bridge.registerAsync(
            name: "auth.token",
            policy: .sensitive(trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["m.example.com"]))
        ) { _ in
            .string("token")
        }

        let echoPolicy = await bridge.policy(for: "echo")
        let tokenPolicy = await bridge.policy(for: "auth.token")
        let echoResponse = await bridge.dispatch(BridgeRequest(id: "echo-1", method: "echo", params: .string("ok")))

        XCTAssertNil(echoPolicy)
        XCTAssertEqual(echoResponse.result, .string("ok"))
        XCTAssertTrue(tokenPolicy?.isSensitive ?? false)
        XCTAssertTrue(tokenPolicy?.requiresTrustedPage ?? false)
        XCTAssertTrue(tokenPolicy?.requiresNonce ?? false)
    }

    func testRouterRejectsPolicyBeforeExecutingHandler() async {
        let bridge = BridgeRouter()
        let executionCount = LockedCounter()
        await bridge.registerAsync(
            name: "auth.token",
            policy: .sensitive(trustPolicy: HybridBridgePageTrustPolicy(exactHosts: ["m.example.com"]))
        ) { _ in
            executionCount.increment()
            return .string("token")
        }

        let response = await bridge.dispatch(
            BridgeRequest(id: "token-1", method: "auth.token", params: .null),
            context: BridgeRequestContext(
                url: URL(string: "https://evil.com/app"),
                origin: "https://evil.com",
                isTrustedPage: false
            )
        )

        XCTAssertEqual(response.error?.code, BridgeError.Code.untrustedPage.rawValue)
        XCTAssertEqual(executionCount.value, 0)
    }

    func testRouterPassesRequestContextToContextHandler() async {
        let bridge = BridgeRouter()
        await bridge.registerAsyncContext(name: "context.read") { _, context in
            .object([
                "origin": .string(context.origin ?? "none"),
                "session": .string(context.pageSessionID ?? "none"),
                "trusted": .bool(context.isTrustedPage)
            ])
        }

        let response = await bridge.dispatch(
            BridgeRequest(id: "ctx-1", method: "context.read", params: .null),
            context: BridgeRequestContext(
                url: URL(string: "https://m.example.com/app"),
                origin: "https://m.example.com",
                pageSessionID: "session-1",
                isTrustedPage: true
            )
        )

        XCTAssertEqual(response.result, .object([
            "origin": .string("https://m.example.com"),
            "session": .string("session-1"),
            "trusted": .bool(true)
        ]))
    }

    func testRouterRejectsMissingNonceAndMissingUserGestureBeforeHandler() async {
        let bridge = BridgeRouter()
        let executionCount = LockedCounter()
        await bridge.registerAsync(
            name: "payment.open",
            policy: HybridBridgeHandlerPolicy(
                requiresUserGesture: true,
                requiresNonce: true
            )
        ) { _ in
            executionCount.increment()
            return .string("opened")
        }

        let missingGesture = await bridge.dispatch(
            BridgeRequest(id: "pay-1", method: "payment.open", params: .null),
            context: BridgeRequestContext(isNonceValid: true)
        )
        let missingNonce = await bridge.dispatch(
            BridgeRequest(id: "pay-2", method: "payment.open", params: .null),
            context: BridgeRequestContext(userGesture: true, isNonceValid: false)
        )

        XCTAssertEqual(missingGesture.error?.code, BridgeError.Code.userGestureRequired.rawValue)
        XCTAssertEqual(missingNonce.error?.code, BridgeError.Code.invalidNonce.rawValue)
        XCTAssertEqual(executionCount.value, 0)
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func increment() {
        lock.lock()
        storage += 1
        lock.unlock()
    }
}

private final class LockedResults: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Result<JSONValue, BridgeError>] = []

    var values: [Result<JSONValue, BridgeError>] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ result: Result<JSONValue, BridgeError>) {
        lock.lock()
        storage.append(result)
        lock.unlock()
    }
}

private final class LockedResponseMap: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Result<JSONValue, BridgeError>] = [:]

    var values: [String: Result<JSONValue, BridgeError>] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(id: String, result: Result<JSONValue, BridgeError>) {
        lock.lock()
        storage[id] = result
        lock.unlock()
    }
}

private extension Result where Success == JSONValue, Failure == BridgeError {
    var successValue: JSONValue? {
        guard case let .success(value) = self else {
            return nil
        }
        return value
    }

    var failureCode: String? {
        guard case let .failure(error) = self else {
            return nil
        }
        return error.code
    }

    var failureDetails: JSONValue? {
        guard case let .failure(error) = self else {
            return nil
        }
        return error.details
    }
}

private extension JSONValue {
    var objectValue: [String: JSONValue]? {
        guard case let .object(values) = self else {
            return nil
        }
        return values
    }
}

private actor AsyncGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isReleased = false

    func open() async {
        if isReleased {
            return
        }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func release() {
        isReleased = true
        continuation?.resume()
        continuation = nil
    }
}

private actor AsyncLatch {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private var isSignalled = false

    func wait() async {
        if isSignalled {
            return
        }
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func signal() {
        guard !isSignalled else {
            return
        }
        isSignalled = true
        let current = continuations
        continuations.removeAll()
        for continuation in current {
            continuation.resume()
        }
    }
}
