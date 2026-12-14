import { render, screen } from "@testing-library/react";
import { expect, test } from "vitest";

import Home from "../page";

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
});
