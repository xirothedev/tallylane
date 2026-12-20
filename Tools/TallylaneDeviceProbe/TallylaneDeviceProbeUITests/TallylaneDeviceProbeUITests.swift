//
//  TallylaneDeviceProbeUITests.swift
//  TallylaneDeviceProbeUITests
//
//  Created by Lê Thành Trung on 6/12/26.
//

import XCTest

final class TallylaneDeviceProbeUITests: XCTestCase {

  override func setUpWithError() throws {
    // Put setup code here. This method is called before the invocation of each test method in the class.

    // In UI tests it is usually best to stop immediately when a failure occurs.
    continueAfterFailure = false

    // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
  }

  override func tearDownWithError() throws {
    // Put teardown code here. This method is called after the invocation of each test method in the class.
  }

  @MainActor
  func testExample() throws {
    // UI tests must launch the application that they test.
    let app = XCUIApplication()
    app.launch()

    // Use XCTAssert and related functions to verify your tests produce the correct results.
    // XCUIAutomation Documentation
    // https://developer.apple.com/documentation/xcuiautomation
  }

  @MainActor
  func testPendingRequestCanBeCheckedWithoutSubmitting() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let check = app.buttons["Kiểm tra yêu cầu đang chờ"]
    XCTAssertTrue(check.waitForExistence(timeout: 10))
    check.tap()
    app.swipeUp()
    let present = app.staticTexts["Đã thấy yêu cầu đang chờ tại thời điểm kiểm tra."]
    let absent = app.staticTexts["Không thấy yêu cầu đang chờ tại thời điểm kiểm tra."]
    XCTAssertTrue(present.waitForExistence(timeout: 10) || absent.waitForExistence(timeout: 10))
    XCTAssertTrue(
      app.staticTexts[
        "Trạng thái có thể đã thay đổi; không thấy yêu cầu không chứng minh tác vụ đã chạy "
          + "xong hoặc có thể gửi lại an toàn."
      ].exists)
  }

  @MainActor
  func testClaimControlsExplainThatSubmissionIsNotEstablished() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    XCTAssertTrue(app.buttons["Kiểm tra yêu cầu đang chờ"].waitForExistence(timeout: 10))
    app.swipeUp()
    XCTAssertTrue(app.buttons["Tạo kho chốt giả mới"].exists)
    XCTAssertTrue(app.buttons["Mở kho chốt giả hiện có"].exists)
    XCTAssertTrue(app.staticTexts["Chưa mở kho chốt giả."].exists)
    XCTAssertTrue(
      app.staticTexts[
        "Chốt chưa dùng không chứng minh việc gửi yêu cầu nền là an toàn. Ứng dụng không tự "
          + "gửi lại."
      ].exists)
  }

  @MainActor
  func testLaunchPerformance() throws {
    // This measures how long it takes to launch your application.
    measure(metrics: [XCTApplicationLaunchMetric()]) {
      XCUIApplication().launch()
    }
  }
}
