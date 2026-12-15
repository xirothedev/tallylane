import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { forecastExpenses, formatVnd, summarizeForecast } from "../src/landing/forecast-example";

const directory = fileURLToPath(new URL(".", import.meta.url));
const total = formatVnd(summarizeForecast(forecastExpenses).remaining);

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
  <rect width="1200" height="630" fill="#fafafa"/>
  <circle cx="1120" cy="60" r="300" fill="#e8eefc" opacity="0.7"/>
  <circle cx="1120" cy="60" r="190" fill="#f3f3f4"/>
  <rect x="0" y="622" width="1200" height="8" fill="#1755c3"/>

  <image href="../public/tallylane.png" x="80" y="56" width="56" height="56"/>
  <text x="150" y="98" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="34" font-weight="600" letter-spacing="-1" fill="#1e1e1e">Tallylane</text>

  <text x="80" y="250" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="66" font-weight="600" letter-spacing="-2.5" fill="#1e1e1e">Biết cần chừa bao nhiêu</text>
  <text x="80" y="330" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="66" font-weight="600" letter-spacing="-2.5" fill="#1e1e1e">trước khi chi.</text>

  <text x="80" y="404" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="30" fill="#5c5d61">Dự báo chi tiêu cho iPhone và iPad</text>

  <rect x="80" y="470" width="450" height="72" rx="36" fill="#e8eefc"/>
  <text x="112" y="502" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="20" fill="#5c5d61">Dự kiến cần chừa</text>
  <text x="112" y="528" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="26" font-weight="600" fill="#1755c3">${total}</text>

  <text x="1120" y="548" text-anchor="end" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="22" fill="#5c5d61">tallylane.resonance.io.vn</text>
</svg>
`;

writeFileSync(join(directory, "og-image.svg"), svg);
execFileSync(
  "rsvg-convert",
  [
    "-w",
    "1200",
    "-h",
    "630",
    join(directory, "og-image.svg"),
    "-o",
    join(directory, "../public/og.png"),
  ],
  { stdio: "inherit" },
);
