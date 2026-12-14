export const vi = {
  brand: "Tallylane",
  metadata: {
    title: "Tallylane — Biết cần chừa bao nhiêu trước khi chi",
    description:
      "Dự báo tiền nhà, điện nước và học phí. Xem con số đến từ đâu và nhận gợi ý để chuẩn bị trước khi chi tiêu.",
  },
  navigation: "Điều hướng chính",
  skip: "Đến nội dung chính",
  preview: "Bản xem trước",
  walkthrough: "Cách hoạt động",
  forecastAction: "Xem dự báo mẫu",
  hero: {
    firstLine: "Biết cần chừa bao nhiêu",
    secondLine: "trước khi chi.",
    description:
      "Tallylane dự báo các khoản sắp tới, từ tiền nhà, điện nước đến học phí. AI giải thích con số và gợi ý cách chuẩn bị.",
    previewDescription:
      "Xem cách Tallylane dự báo tiền nhà, điện nước và học phí. AI giải thích những khoản sắp đến và gợi ý cách chuẩn bị.",
  },
  forecast: {
    title: "Dự báo mẫu",
    exampleLabel: "Dữ liệu minh họa",
    horizon: "Từ nay đến cuối tháng",
    total: "Dự kiến cần chừa",
    breakdown: "Các khoản sắp đến",
    sources: "Xem căn cứ dự báo",
    missingNote: "Khoản cần bổ sung chưa được tính vào dự báo.",
    statuses: {
      known: "Đã biết",
      estimated: "Ước tính",
      missing: "Cần bổ sung",
    },
    expenses: {
      rent: {
        label: "Tiền nhà",
        source: "Số tiền theo hợp đồng thuê đã xác nhận.",
      },
      tuition: {
        label: "Học phí",
        source: "Số tiền theo thông báo học phí đã xác nhận.",
      },
      electricity: {
        label: "Tiền điện",
        source: "Ước tính dựa trên hóa đơn các tháng trước.",
      },
      water: {
        label: "Tiền nước",
        source: "Ước tính dựa trên hóa đơn các tháng trước.",
      },
      parking: {
        label: "Phí gửi xe",
        source: "Cần bổ sung số tiền hoặc hóa đơn của kỳ này.",
      },
    },
  },
  suggestion: {
    label: "Gợi ý AI minh họa",
    title: "Chừa tiền nhà và học phí trước.",
    description: (knownTotal: string) =>
      `Các khoản có số tiền xác nhận cộng lại là ${knownTotal}. Khi có hóa đơn điện nước, cập nhật số thực tế để dự báo phản ánh đúng phần còn phải trả.`,
  },
  process: {
    title: "Lên kế hoạch trước khi chi",
    steps: [
      {
        title: "Nhận ra khoản sắp đến",
        description:
          "Tập hợp các khoản đã biết và xem gợi ý về khoản định kỳ dựa trên lịch sử giao dịch bạn cung cấp.",
      },
      {
        title: "Hiểu con số dự kiến",
        description:
          "Xem căn cứ của từng khoản và biết khoản nào là ước tính hoặc còn thiếu dữ liệu.",
      },
      {
        title: "Chọn việc cần làm tiếp",
        description: "Xem gợi ý theo tình hình của bạn và cập nhật dự báo khi có thông tin mới.",
      },
    ],
  },
  faq: {
    title: "Câu hỏi thường gặp",
    items: [
      {
        question: "Dự báo mẫu tính những khoản nào?",
        answer:
          "Ví dụ này cộng những khoản còn phải trả đến cuối tháng. Mở “Xem căn cứ dự báo” trong ví dụ để xem nguồn và cách ước tính từng khoản. Các khoản đã thanh toán thuộc phần chi tiêu đã ghi nhận của tháng.",
      },
      {
        question: "Nếu chưa có hóa đơn thì sao?",
        answer:
          "Tallylane có thể dùng dữ liệu phù hợp để ước tính và hiển thị căn cứ. Khoản chưa đủ dữ liệu hiện “Cần bổ sung” và để trống số tiền.",
      },
      {
        question: "AI làm gì trong dự báo?",
        answer:
          "AI đề xuất các khoản định kỳ có căn cứ, giải thích số liệu và gợi ý cách chuẩn bị. Tổng tiền được tính từ các khoản đã được kiểm tra, và bạn quyết định sẽ làm gì tiếp theo.",
      },
    ],
  },
  release: {
    title: "Thông tin phát hành",
    availability: {
      unverified: "Thông tin phát hành sẽ được cập nhật tại đây.",
      prerelease: "Tallylane đang trong giai đoạn trước phát hành.",
      available: "Tallylane đã có trên App Store.",
    },
    platform: {
      ios: (version: string) => `iPhone chạy iOS ${version} trở lên`,
      ipados: (version: string) => `iPad chạy iPadOS ${version} trở lên`,
    },
    feature: {
      "spending-forecast": "Dự báo chi tiêu",
      "financial-suggestions": "Gợi ý quản lý tiền",
    },
    featurePreview: "Bản thử nghiệm",
    storeAction: "Xem trên App Store",
  },
  backToTop: "Về đầu trang",
  notFound: {
    title: "Trang này không có ở đây.",
    description: "Bạn có thể quay lại trang chủ để xem dự báo mẫu.",
    home: "Về trang chủ",
  },
};
