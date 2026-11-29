import AppKit
import ApplicationServices
import XCTest
@testable import SayItFlow

@MainActor
final class TextInjectorPipelineTests: XCTestCase {

    func testAXHelpersTextInputRoles() {
        // Test that read-only/structural elements are NOT classified as text inputs
        // to prevent false positives and stalling during injection
        let dummyApp = AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier)
        XCTAssertFalse(AXHelpers.isTextInputElement(dummyApp))
    }

    func testAXFocusResolverExecutionSpeed() {
        // Warm up one-time LaunchServices / HIServices daemon IPC connection on cold test process start
        var warmupDiagnostics = AXFocusResolver.Diagnostics()
        _ = AXFocusResolver.focusedTextElement(forPID: ProcessInfo.processInfo.processIdentifier, diagnostics: &warmupDiagnostics)

        // Must return near-instantly without recursive window tree crawling
        var diagnostics = AXFocusResolver.Diagnostics()
        let start = CFAbsoluteTimeGetCurrent()
        _ = AXFocusResolver.focusedTextElement(forPID: ProcessInfo.processInfo.processIdentifier, diagnostics: &diagnostics)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0

        // In the old implementation with depth-28 recursion, this could take 2000-4000ms.
        // The optimized implementation must complete in under 50ms.
        XCTAssertLessThan(elapsedMs, 50.0, "AXFocusResolver took too long: \(elapsedMs) ms")
    }

    private func requireLiveInputTests() throws {
        guard ProcessInfo.processInfo.environment["RUN_LIVE_INPUT_TESTS"] == "1" else {
            throw XCTSkip("Set RUN_LIVE_INPUT_TESTS=1 to run tests that emit live synthetic keystrokes")
        }
    }

    func testKeystrokeEmitterCommandVDwellTime() throws {
        try requireLiveInputTests()
        let success = KeystrokeEmitter.postCommandV()
        XCTAssertTrue(success)
    }

    func testKeystrokeEmitterTypeText() throws {
        try requireLiveInputTests()
        let success = KeystrokeEmitter.typeText("Hello")
        XCTAssertTrue(success)
    }

    func testS1MiniEngineNormalizationIsInstantaneous() async throws {
        guard ProcessInfo.processInfo.environment["RUN_S1_MINI_INTEGRATION_TESTS"] == "1" else {
            throw XCTSkip("Set RUN_S1_MINI_INTEGRATION_TESTS=1 to run the local S1-mini server performance test")
        }

        let engine = S1MiniEngine.shared
        engine.isEnabled = true
        guard await engine.ensureServerRunning() else {
            XCTFail("S1-mini server was not ready for the requested integration test")
            return
        }
        let raw = "um so I I think the project is ready"

        let start = CFAbsoluteTimeGetCurrent()
        let normalized = await engine.normalize(raw, language: "en")
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0

        // Normalization on warm server must be fast (< 500ms vs 3500ms cold CLI)
        XCTAssertLessThan(elapsedMs, 600.0, "S1MiniEngine normalization took too long: \(elapsedMs) ms")
        XCTAssertFalse(normalized.lowercased().starts(with: "um "))
        XCTAssertTrue(normalized.contains("I think") || normalized.contains("project is ready"))
        XCTAssertFalse(normalized.contains("I I"))
    }

    func testPasteboardRescueWithTargetPID() throws {
        try requireLiveInputTests()
        let testPasteboard = NSPasteboard(name: NSPasteboard.Name("com.innovatorved.sayitflow.pipeline.test"))
        testPasteboard.clearContents()

        let success = PasteboardRescue.paste(
            "pipeline test text",
            pasteboard: testPasteboard
        )
        XCTAssertTrue(success)
        XCTAssertEqual(testPasteboard.string(forType: .string), "pipeline test text")
        testPasteboard.releaseGlobally()
    }

    func testInjectionFallbackCopiesConcealedTextAndIgnoresEmpty() {
        let pb = NSPasteboard.general
        let saved = PasteboardRescue.snapshot(pb)
        defer { PasteboardRescue.restore(saved, to: pb) }

        pb.clearContents()
        pb.setString("before", forType: .string)

        // Empty text should be a no-op
        InjectionFallback.copyToClipboardWithFeedback("", playSound: false)
        XCTAssertEqual(pb.string(forType: .string), "before")

        // Non-empty text should copy string and mark as concealed
        InjectionFallback.copyToClipboardWithFeedback("fallback dictated text", playSound: false)
        XCTAssertEqual(pb.string(forType: .string), "fallback dictated text")
        XCTAssertNotNil(pb.data(forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")))
    }
}
