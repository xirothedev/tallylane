import type { MetadataRoute } from "next";
import { languageAlternates, locales, routeHref, routes, type RouteKey } from "../landing/i18n";
import { siteUrl } from "../landing/seo";

export const dynamic = "force-static";

const priorities: Record<RouteKey, number> = { home: 1, features: 0.8, privacy: 0.3 };

export default function sitemap(): MetadataRoute.Sitemap {
  const lastModified = new Date();
  // The privacy notice is noindex, so it must not be advertised here.
  const routeKeys = (Object.keys(routes) as RouteKey[]).filter((route) => route !== "privacy");

  return routeKeys.flatMap((route) =>
    locales.map((locale) => ({
      url: `${siteUrl}${routeHref(route, locale)}`,
      lastModified,
      changeFrequency: route === "home" ? ("monthly" as const) : ("yearly" as const),
      priority: priorities[route],
      alternates: {
        languages: Object.fromEntries(
          Object.entries(languageAlternates(route)).map(([code, href]) => [
            code,
            `${siteUrl}${href}`,
          ]),
        ),
      },
    })),
  );
}
