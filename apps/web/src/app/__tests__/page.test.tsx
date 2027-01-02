import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test } from "vitest";

import { forecastExpenses, formatVnd, summarizeForecast } from "../../landing/forecast-example";
import Home from "../(vi)/page";
import PrivacyPage from "../(vi)/privacy/page";
import { PrivacyPage as LocalizedPrivacyPage } from "../../landing/privacy-page";

afterEach(cleanup);

test("the primary action leads to the end-of-month forecast example", () => {
  render(<Home />);
  expect(screen.getByRole("heading", { level: 1 }).textContent).toMatch(
    /Biết cần chừa bao nhiêu trước khi chi/,
  );
  const target = screen.getAllByRole("link", { name: "Xem dự báo mẫu" })[0].getAttribute("href");
  const forecast = screen.getByRole("region", { name: "Dự báo mẫu" });
  expect(`#${forecast.id}`).toBe(target);
  expect(forecast.textContent).toContain("8.500.000");
  expect(forecast.textContent).toContain("Cần bổ sung");
  expect(screen.getByRole("link", { name: "Dữ liệu và quyền riêng tư" }).getAttribute("href")).toBe(
    "/privacy",
  );
});

test("the preview keeps media actions and the forecast capture description", () => {
  render(<Home />);
  expect(screen.getByRole("link", { name: "Tính năng" }).getAttribute("href")).toBe("/features");
  expect(
    screen
      .getAllByRole("link", { name: "Tải video MP4" })
      .every((link) => link.hasAttribute("download")),
  ).toBe(true);
  const capture = screen.getByRole("img", { name: /^Tallylane trên iPhone với dữ liệu minh họa/ });
  expect(capture.getAttribute("alt")).toContain(
    formatVnd(summarizeForecast(forecastExpenses).remaining),
  );
  expect(screen.queryByText("Bản xem trước")).toBeNull();
  expect(screen.queryByText("1 phút 15 giây · Bản chạy thử")).toBeNull();
});

test("the privacy route names the build scope and the deletion controls", () => {
  render(<PrivacyPage />);
  expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("Dữ liệu và quyền riêng tư");
  expect(screen.getByText(/giai đoạn trước phát hành/)).toBeTruthy();
  expect(screen.getByRole("heading", { name: "Dữ liệu lưu trên máy chủ" })).toBeTruthy();
  expect(screen.getByText(/Bạn có thể xóa tài khoản trong ứng dụng/)).toBeTruthy();
  expect(screen.getByText(/Automation bạn tạo hoặc chỉnh sửa cũng được lưu/)).toBeTruthy();
  expect(screen.getByText(/lethanhtrung\.trungle@gmail\.com/)).toBeTruthy();
});

test("the English privacy route makes the same disclosures", () => {
  render(<LocalizedPrivacyPage locale="en" />);
  expect(screen.getByRole("heading", { name: "Data stored on the server" })).toBeTruthy();
  expect(screen.getByText(/You can delete your account in the app/)).toBeTruthy();
  expect(screen.getByText(/the text you review is sent to the Tallylane API/)).toBeTruthy();
  expect(screen.getByText(/Automations you create or change are stored too/)).toBeTruthy();
  expect(screen.getByText(/lethanhtrung\.trungle@gmail\.com/)).toBeTruthy();
});
