import Flutter
import MapSocket
import UIKit
import XCTest

@testable import mapsocket_flutter

/// Argument mapping in the Swift side of the plugin. No network calls.
class RunnerTests: XCTestCase {

  func testPresetWithOverrides() throws {
    let options = try MapSocketFlutterPlugin.trackingOptions([
      "preset": "responsive",
      "desiredIntervalSeconds": 60,
      "desiredAccuracy": "low",
    ])
    XCTAssertEqual(options.preset, "responsive")
    XCTAssertEqual(options.desiredIntervalSeconds, 60)
    XCTAssertEqual(options.desiredAccuracy, .low)
    XCTAssertTrue(options.stopWhenStationary)
  }

  func testCustomNeedsInterval() {
    XCTAssertThrowsError(try MapSocketFlutterPlugin.trackingOptions(["preset": "custom"]))
  }

  func testTripOptionsParseDates() throws {
    let options = try MapSocketFlutterPlugin.tripOptions([
      "externalId": "order-42",
      "mode": "car",
      "scheduledArrivalAt": "2026-12-11T11:00:00.000Z",
      "metadata": ["priority": "high"],
    ])
    XCTAssertEqual(options.mode, .car)
    XCTAssertEqual(options.scheduledArrivalAt, ISO8601DateFormatter().date(from: "2026-12-11T11:00:00Z"))
    XCTAssertEqual(options.metadata?["priority"], "high")
  }

  func testSecretKeyIsRefusedNatively() {
    let plugin = MapSocketFlutterPlugin()
    let call = FlutterMethodCall(methodName: "initialize", arguments: ["publishableKey": "sk_live_example"])
    let done = expectation(description: "result")
    plugin.handle(call) { result in
      XCTAssertEqual((result as? FlutterError)?.code, "secret_key_not_allowed")
      done.fulfill()
    }
    waitForExpectations(timeout: 1)
  }
}
