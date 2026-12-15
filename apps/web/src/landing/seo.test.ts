import { expect, test } from "vitest";
import { forecastExpenses, summarizeForecast } from "./forecast-example";
import { getDictionary, locales, routeHref, routes, type RouteKey } from "./i18n";
import { buildLlmsText } from "./llms";
import { pageMetadata } from "./seo";
import { buildStructuredData } from "./structured-data";

test("canonical URLs follow the locale route table", () => {
  for (const route of Object.keys(routes) as Array<keyof typeof routes>) {
    for (const locale of ["vi", "en"] as const) {
      const metadata = pageMetadata({
        locale,
        route,
        title: "Title",
        description: "Description",
        imageAlt: "Alt",
      });

      expect(metadata.alternates?.canonical).toBe(routes[route][locale]);
      expect(metadata.alternates?.languages).toMatchObject({
        vi: routes[route].vi,
        en: routes[route].en,
        "x-default": routes[route].vi,
      });
    }
  }
});

test("the privacy notice stays out of search results", () => {
  const metadata = pageMetadata({
    locale: "vi",
    route: "privacy",
    title: "Title",
    description: "Description",
    index: false,
    imageAlt: "Alt",
  });

  expect(metadata.robots).toMatchObject({ index: false, follow: false });
});

test("structured data only claims what the release bundle verifies", () => {
  const dict = getDictionary("vi");
  const data = buildStructuredData({ locale: "vi", route: "home", dict });
  const graph = data["@graph"] as Array<Record<string, unknown>>;
  const app = graph.find((node) => node["@type"] === "SoftwareApplication");
  const faq = graph.find((node) => node["@type"] === "FAQPage") as {
    mainEntity: unknown[];
  };

  expect(app).toBeDefined();
  expect(app).not.toHaveProperty("offers");
  expect(app).not.toHaveProperty("aggregateRating");
  expect(app).not.toHaveProperty("downloadUrl");
  expect(faq.mainEntity).toHaveLength(dict.faq.items.length);
});

test("the hero capture description quotes the worked forecast total", () => {
  const total = summarizeForecast(forecastExpenses).remaining;

  expect(getDictionary("vi").hero.captureAlt).toContain(
    new Intl.NumberFormat("vi-VN").format(total),
  );
  expect(getDictionary("en").hero.captureAlt).toContain(
    new Intl.NumberFormat("en-US").format(total),
  );
});

test("llms.txt lists every localized route from the route table", () => {
  const text = buildLlmsText();

  for (const route of Object.keys(routes) as RouteKey[]) {
    for (const locale of locales) {
      expect(text).toContain(`https://tallylane.resonance.io.vn${routeHref(route, locale)}`);
    }
  }
});

test("both locales keep the same landing copy shape", () => {
  const vi = getDictionary("vi");
  const en = getDictionary("en");

  expect(en.features.examples.map(({ id }) => id)).toEqual(
    vi.features.examples.map(({ id }) => id),
  );
  expect(en.faq.items).toHaveLength(vi.faq.items.length);
  expect(en.process.steps).toHaveLength(vi.process.steps.length);
  expect(Object.keys(en.forecast.expenses)).toEqual(Object.keys(vi.forecast.expenses));
  expect(Object.keys(en.release.feature)).toEqual(Object.keys(vi.release.feature));
});
