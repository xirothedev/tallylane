import UIKit
import XCTest

@MainActor
final class SidebarSelectionTests: XCTestCase {
  func testSelectionAssetKeepsWhiteForegroundReadableAcrossTraits() throws {
    let color = try XCTUnwrap(UIColor(named: "SidebarSelection", in: .main, compatibleWith: nil))
    for style: UIUserInterfaceStyle in [.light, .dark] {
      for contrast: UIAccessibilityContrast in [.normal, .high] {
        let traits = UITraitCollection(traitsFrom: [
          UITraitCollection(userInterfaceStyle: style),
          UITraitCollection(accessibilityContrast: contrast),
        ])
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        XCTAssertTrue(color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a))
        func linear(_ value: CGFloat) -> CGFloat {
          value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        XCTAssertGreaterThanOrEqual(1.05 / (luminance + 0.05), 4.5, "\(style), \(contrast)")
        XCTAssertEqual(a, 1, accuracy: 0.001)
      }
    }
  }
}
