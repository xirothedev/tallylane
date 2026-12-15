import { en } from "./locales/en";
import { vi } from "./locales/vi";

export const locales = ["vi", "en"] as const;

export type Locale = (typeof locales)[number];

export const defaultLocale: Locale = "vi";

export type Dictionary = typeof vi;

const dictionaries: Record<Locale, Dictionary> = { vi, en };

export function getDictionary(locale: Locale): Dictionary {
  return dictionaries[locale];
}

/**
 * The canonical path of every page in each locale. Vietnamese is served
 * without a prefix; English lives under /en.
 */
export const routes = {
  home: { vi: "/", en: "/en" },
  features: { vi: "/features", en: "/en/features" },
  privacy: { vi: "/privacy", en: "/en/privacy" },
} as const;

export type RouteKey = keyof typeof routes;

export function routeHref(route: RouteKey, locale: Locale): string {
  return routes[route][locale];
}

export function alternateLocale(locale: Locale): Locale {
  return locale === "vi" ? "en" : "vi";
}

export function languageAlternates(route: RouteKey): Record<string, string> {
  return {
    vi: routes[route].vi,
    en: routes[route].en,
    "x-default": routes[route].vi,
  };
}
