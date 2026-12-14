import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test } from "vitest";

import Home from "../page";
import PrivacyPage from "../privacy/page";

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

test("the privacy route names the build scope and the deletion controls", () => {
  render(<PrivacyPage />);
  expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("Dữ liệu và quyền riêng tư");
  expect(screen.getByText(/bản thử nghiệm nội bộ/)).toBeTruthy();
  expect(screen.getByRole("heading", { name: "Xóa dữ liệu" })).toBeTruthy();
});
