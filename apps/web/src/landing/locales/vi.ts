export const vi = {
  brand: "Tallylane",
  home: "Trang chủ",
  metadata: {
    title: "Tallylane — Dự báo chi tiêu, biết cần chừa bao nhiêu trước khi chi",
    description:
      "App quản lý chi tiêu dự báo tiền nhà, điện nước và học phí đến cuối tháng, giải thích từng khoản và gợi ý cách chuẩn bị trước khi bạn chi tiền.",
  },
  navigation: "Điều hướng chính",
  skip: "Đến nội dung chính",
  language: {
    switchLabel: "Chuyển ngôn ngữ",
    english: "English",
    vietnamese: "Tiếng Việt",
  },
  demoAction: "Xem video",
  forecastAction: "Xem dự báo mẫu",
  hero: {
    firstLine: "Biết cần chừa",
    quantity: "bao nhiêu",
    secondLine: "trước khi chi.",
    description:
      "Tallylane nhìn trước các khoản sắp tới — tiền nhà, điện nước, học phí — giải thích từng con số và gợi ý bạn nên chuẩn bị gì trước khi tiêu.",
    previewDescription:
      "Tallylane tính khoản bạn cần để riêng cho tiền nhà, điện nước và học phí, rồi chỉ rõ từng con số đến từ đâu.",
    captureAlt: (total: string) =>
      `Tallylane trên iPhone với dữ liệu minh họa. Dự kiến cần chừa ${total} cho tiền nhà, học phí và điện nước. Phí gửi xe đang chờ số tiền kỳ này.`,
  },
  demo: {
    title: "Xem Tallylane hoạt động",
    captions: "Tiếng Việt",
    fallback: "Tải video MP4",
    play: "Phát video giới thiệu Tallylane",
    unavailable: "Chưa phát được video. Bạn có thể tải bản MP4 để xem.",
  },
  features: {
    title: "Tính năng",
    headline: "Ghi một giao dịch. Hiểu cả tháng của bạn.",
    description:
      "Xem Tallylane hoạt động trên iPhone và iPad với dữ liệu minh họa: từ ảnh biên lai đến dự báo và việc cần làm tiếp theo.",
    play: "Phát minh họa",
    stop: "Dừng minh họa",
    unavailable: "Chưa tải được ảnh động. Bạn có thể thử phát lại.",
    examples: [
      {
        id: "receipt",
        title: "Ghi giao dịch từ ảnh",
        description:
          "Chọn ảnh biên lai, Tallylane đọc giúp bạn. Bạn chỉ cần kiểm tra số tiền và chiều tiền được gợi ý trước khi lưu.",
        alt: "Biên lai mẫu được đọc thành giao dịch tiền ra 73.500 đồng.",
      },
      {
        id: "draft",
        title: "Hoàn tất giao dịch nháp",
        description:
          "Bản nháp chưa xong được nhắc đúng lúc: mở lại từ Công việc, bổ sung mục còn thiếu rồi xác nhận chỉ trong một lượt.",
        alt: "Bản nháp 48.200 đồng được phân loại là chi tiêu và xác nhận.",
      },
      {
        id: "search",
        title: "Tìm lại giao dịch",
        description:
          "Tìm theo từ khóa và mở đúng giao dịch gốc để xem số tiền, nguồn nhập và nội dung — không phải đoán lại.",
        alt: "Kết quả tìm tiền thuê mở giao dịch tháng 10 trị giá 3.200.000 đồng.",
      },
      {
        id: "task",
        title: "Theo dõi công việc",
        description:
          "Biến việc cần xử lý thành danh sách rõ ràng: tạo, theo dõi trạng thái và đánh dấu xong khi đã đối chiếu.",
        alt: "Công việc đối chiếu tiền thuê tháng này chuyển sang trạng thái đã xong.",
      },
      {
        id: "agent",
        title: "Yêu cầu Agent chuẩn bị bản nháp",
        description:
          "Mô tả việc bạn muốn tự động hóa. Agent chuẩn bị bản nháp để bạn xem lại trước khi duyệt.",
        alt: "Agent nhận yêu cầu xem lại chi tiêu đi chợ và hiện bản nháp để duyệt.",
      },
      {
        id: "automation",
        title: "Duyệt và chạy thử tự động hóa",
        description:
          "Duyệt bản nháp, chạy thử trên dữ liệu mẫu và mở từng giao dịch tham chiếu ngay trong Hộp thư.",
        alt: "Tự động hóa theo dõi tiền thuê được duyệt, sau đó kết quả trong Hộp thư hiện ba nguồn tham chiếu.",
      },
    ],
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
    title: "Chốt tiền nhà và học phí trước.",
    description: (knownTotal: string) =>
      `Các khoản có số tiền xác nhận cộng lại là ${knownTotal}. Khi có hóa đơn điện nước, cập nhật số thực tế để dự báo phản ánh đúng phần còn phải trả.`,
  },
  process: {
    title: "Ba bước để không bị cuối tháng làm bất ngờ",
    steps: [
      {
        title: "Nhìn thấy khoản sắp đến",
        description:
          "Tallylane gom các khoản đã biết và gợi ý khoản định kỳ từ lịch sử giao dịch bạn cung cấp.",
      },
      {
        title: "Hiểu con số dự kiến",
        description:
          "Mỗi khoản đều có căn cứ: đâu là số đã xác nhận, đâu là ước tính, đâu còn thiếu dữ liệu.",
      },
      {
        title: "Chọn việc cần làm tiếp",
        description:
          "Nhận gợi ý phù hợp tình hình của bạn và cập nhật dự báo ngay khi có thông tin mới.",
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
      {
        question: "Tôi nhập dữ liệu vào Tallylane bằng cách nào?",
        answer:
          "Bạn có thể nhập tay, chia sẻ ảnh chụp màn hình hoặc ảnh biên lai, nhập CSV, hoặc dùng Phím tắt đã cấu hình. Trường nào chưa nhận ra sẽ để trống để bạn bổ sung.",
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
  privacy: {
    title: "Dữ liệu và quyền riêng tư",
    scope: "Thông tin này áp dụng cho bản thử nghiệm nội bộ của ứng dụng Tallylane.",
    sections: [
      {
        title: "Dữ liệu trên thiết bị",
        body: "Tallylane lưu công việc, dự án, tài liệu và tùy chọn trên thiết bị. Khi bạn lưu tài liệu có tệp đính kèm, ứng dụng giữ một bản sao để bạn có thể mở lại. Nội dung Agent được giữ trong phiên sử dụng.",
      },
      {
        title: "Soạn Automation",
        body: "Mô hình Apple trên thiết bị có thể xử lý nội dung bạn gửi để soạn Automation khi thiết bị và ngôn ngữ hỗ trợ. Bản thử dùng dữ liệu mẫu cho giao dịch và dự báo.",
      },
      {
        title: "Chẩn đoán tùy chọn",
        body: "Khi bạn bật chẩn đoán, Tallylane đếm một số sự kiện kỹ thuật trong phiên. Ứng dụng giữ số đếm trên thiết bị và xóa số đếm khi bạn tắt tùy chọn hoặc đóng ứng dụng.",
      },
      {
        title: "Xóa dữ liệu",
        body: "Trong mục Quyền riêng tư của Cài đặt, bạn có thể xóa công việc và tài liệu cá nhân, lịch sử Agent chính và dữ liệu Phím tắt đã lưu. Các thao tác này áp dụng cho dữ liệu của ứng dụng trên thiết bị. Tệp gốc và bản sao lưu đã có được quản lý ở nơi bạn lưu chúng.",
      },
    ],
    home: "Về trang Tallylane",
  },
  notFound: {
    title: "Trang này không có ở đây.",
    description: "Bạn có thể quay lại trang chủ để xem dự báo mẫu.",
    home: "Về trang chủ",
  },
};
