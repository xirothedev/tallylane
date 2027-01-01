import { getDictionary, locales, routeHref, routes, type Locale, type RouteKey } from "./i18n";
import { siteUrl } from "./seo";

const pageLabels: Record<RouteKey, string> = {
  home: "Landing",
  features: "Features",
  privacy: "Privacy notice",
};

function pageDescription(route: RouteKey, locale: Locale): string {
  const dict = getDictionary(locale);
  if (route === "home") return dict.metadata.description;
  if (route === "features") return dict.features.description;
  return dict.privacy.scope;
}

export function buildLlmsText(): string {
  const pages = (Object.keys(routes) as RouteKey[]).flatMap((route) =>
    locales.map((locale) => {
      const language = locale === "vi" ? "Vietnamese" : "English";
      return `- [${pageLabels[route]} (${language})](${siteUrl}${routeHref(route, locale)}): ${pageDescription(route, locale)}`;
    }),
  );

  return [
    "# Tallylane",
    "",
    "> Tallylane is a Vietnamese-first personal finance app for iPhone and iPad. It records transactions, forecasts the rest of the month's spending, explains where every figure comes from, and suggests what to prepare before spending.",
    "",
    "## Pages",
    "",
    ...pages,
    "",
    "## Key facts",
    "",
    "- Monthly spending forecast = actual spending recorded + remaining spending estimate through the end of the month. Each amount is counted once.",
    "- Amounts, totals, and forecasts are calculated deterministically from checked inputs. AI proposes expense candidates and explains figures; it does not compute the total.",
    "- The forecast separates confirmed amounts, estimates, and expenses that still need input. Missing amounts are left blank rather than invented.",
    "- Users provide data manually, from screenshots or receipt photos, through CSV import, or from bank notifications through their own SePay account.",
    "- The app requires sign-in. Account data is stored on the Tallylane server; see the privacy page.",
    "",
    "## Limits",
    "",
    "- Release availability, platform requirements, and App Store links are not verified yet, so this site publishes no store link or version claim.",
    "- The sample forecast uses synthetic data.",
    "",
  ].join("\n");
}
