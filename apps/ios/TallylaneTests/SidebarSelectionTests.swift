import UIKit
import XCTest

@MainActor
final class SidebarSelectionTests: XCTestCase {
  func testSelectionAssetKeepsWhiteForegroundReadableAcrossTraits() throws {
    let color = try XCTUnwrap(UIColor(named: "SidebarSelection", in: .main, compatibleWith: nil))
    for style: UIUserInterfaceStyle in [.light, .dark] {
      for contrast: UIAccessibilityContrast in [.normal, .high] {
        let traits = UITraitCollection(mutations: { traits in
          traits.userInterfaceStyle = style
          traits.accessibilityContrast = contrast
        })
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        XCTAssertTrue(
          color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        func linear(_ value: CGFloat) -> CGFloat {
          value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        XCTAssertGreaterThanOrEqual(1.05 / (luminance + 0.05), 4.5, "\(style), \(contrast)")
        XCTAssertEqual(alpha, 1, accuracy: 0.001)
      }
    }
  }
}
