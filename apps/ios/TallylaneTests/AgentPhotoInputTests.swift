#if canImport(Tallylane)
  import Testing
  import UIKit
  @testable import Tallylane

  @MainActor
  struct AgentPhotoInputTests {
    @Test func onlyOneNonzeroSignedAmountBecomesASuggestion() {
      #expect(
        AgentPhotoReview.review(text: "Chuyển khoản\n-120.000 VND")
          == .suggestion(amount: 120_000, inflow: false))
      #expect(
        AgentPhotoReview.review(text: "Đã nhận +85,000 VND")
          == .suggestion(amount: 85_000, inflow: true))
      #expect(AgentPhotoReview.review(text: "-120.000 VND\n+85,000 VND") == .needsReview)
      #expect(AgentPhotoReview.review(text: "0 VND\n-0 VND") == .needsReview)
      #expect(AgentPhotoReview.review(text: "Mã xác thực: 123456\n-120.000 VND") == .sensitive)
    }

    @Test func extractsOneAmountWithOnDeviceOCR() async throws {
      let canvas = CGRect(x: 0, y: 0, width: 640, height: 200)
      let renderer = UIGraphicsImageRenderer(bounds: canvas)
      let photo = renderer.image { context in
        UIColor.white.setFill()
        context.fill(canvas)
        ("-120,000 VND" as NSString).draw(
          at: CGPoint(x: 60, y: 62),
          withAttributes: [.font: UIFont.systemFont(ofSize: 56), .foregroundColor: UIColor.black])
      }
      let image = try #require(photo.cgImage)
      let review = try await AgentPhotoReview.read(image)
      #expect(review == .suggestion(amount: 120_000, inflow: false))
    }

    @Test func primaryScreenshotAmountIsSeparateFromBackgroundAndFees() {
      let confirmation = "Giao dịch thành công\n60.000 đ\nHóa đơn\n22:00"
      #expect(
        AgentPhotoReview.review(text: confirmation) == .suggestion(amount: 60_000, inflow: nil))
      let wallet = "Chi Tiết Giao Dịch\nNẠP TIỀN VÀO VÍ\n+3.600.000đ\nTrạng thái\nPhí 0 đ"
      #expect(
        AgentPhotoReview.review(text: wallet) == .suggestion(amount: 3_600_000, inflow: true))
      let bank = "-15,000 VND\n+90,000 VND\nChi tiết giao dịch\n27,000 VND\nChuyển khoản từ"
      #expect(AgentPhotoReview.review(text: bank) == .suggestion(amount: 27_000, inflow: nil))
      #expect(
        AgentPhotoReview.review(text: "Tiền ra\n25,000 VND")
          == .suggestion(amount: 25_000, inflow: false))
      #expect(AgentPhotoReview.review(text: "25,000 VND\n90,000 VND") == .needsReview)
      #expect(
        AgentPhotoReview.review(text: "Giao dich thanh cong\n60.000 d")
          == .suggestion(amount: 60_000, inflow: nil))
      #expect(AgentPhotoReview.review(text: "60.000 d") == .needsReview)
      #expect(
        AgentPhotoReview.review(text: "Biên nhận\n60.000 đ")
          == .suggestion(amount: 60_000, inflow: nil))
    }

    @Test func readsAnUnsignedDongAmountFromAReceiptImage() async throws {
      let canvas = CGRect(x: 0, y: 0, width: 920, height: 640)
      let receipt = UIGraphicsImageRenderer(bounds: canvas).image { context in
        UIColor.white.setFill()
        context.fill(canvas)
        ("Giao dịch thành công" as NSString).draw(
          at: CGPoint(x: 60, y: 60),
          withAttributes: [.font: UIFont.systemFont(ofSize: 58), .foregroundColor: UIColor.black])
        ("60.000 đ" as NSString).draw(
          at: CGPoint(x: 60, y: 175),
          withAttributes: [.font: UIFont.systemFont(ofSize: 100), .foregroundColor: UIColor.black])
        ("22:00 - 12/12/2026" as NSString).draw(
          at: CGPoint(x: 60, y: 315),
          withAttributes: [.font: UIFont.systemFont(ofSize: 48), .foregroundColor: UIColor.black])
        ("Memo: Internet bill" as NSString).draw(
          at: CGPoint(x: 60, y: 405),
          withAttributes: [.font: UIFont.systemFont(ofSize: 48), .foregroundColor: UIColor.black])
      }
      let data = try #require(receipt.pngData())
      let image = try #require(AgentPhotoReview.image(from: data))
      let result = try await AgentPhotoReview.readDetails(image)
      #expect(result.review == .suggestion(amount: 60_000, inflow: nil))
      #expect(result.date?.timeIntervalSince1970 == 1_797_087_600)
      #expect(result.description == "Internet bill")
    }

    @Test func readsOnlyForegroundReceiptMetadata() {
      let result = AgentPhotoReview.details(
        text: """
          01/01/2020 08:00
          -77,000 VND
          Chi tiết giao dịch
          27,000 VND
          Tên tài khoản
          Tài khoản mẫu
          Nội dung
          Phí thường niên
          Thời gian
          12/12/2026 08:37:16
          Mã giao dịch
          TEST001
          """)
      #expect(result.review == .suggestion(amount: 27_000, inflow: nil))
      #expect(result.date != nil)
      #expect(result.description == "Phí thường niên")
      #expect(AgentPhotoReview.details(text: "31/02/2026 09:00").date == nil)
      #expect(AgentPhotoReview.details(text: "12/12/2026 09:00\n12/12/2026 08:00").date == nil)
    }
  }
#endif
