import { expect, test } from "vitest";
import { siteUrl } from "../../landing/seo";
import robots from "../robots";
import sitemap from "../sitemap";

test("robots.txt points crawlers at the sitemap and allows the site", () => {
  const result = robots();
  expect(result.sitemap).toBe(`${siteUrl}/sitemap.xml`);
  expect(result.rules).toMatchObject([{ userAgent: "*", allow: "/" }]);
});

test("the sitemap lists every locale of every route with absolute alternates", () => {
  const entries = sitemap();
  expect(entries).toHaveLength(4);
  expect(entries.some(({ url }) => url.includes("/privacy"))).toBe(false);

  for (const entry of entries) {
    expect(entry.url.startsWith(siteUrl)).toBe(true);
    const hrefs = Object.values(entry.alternates?.languages ?? {}).filter(
      (href): href is string => typeof href === "string",
    );
    expect(hrefs).toHaveLength(3);
    for (const href of hrefs) {
      expect(href.startsWith(`${siteUrl}/`) || href === siteUrl).toBe(true);
    }
  }
});
