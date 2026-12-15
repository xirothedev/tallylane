import type { Metadata } from "next";
import { languageAlternates, routeHref, type Locale, type RouteKey } from "./i18n";

export const siteUrl = "https://tallylane.resonance.io.vn";

export const ogImage = {
  path: "/og.png",
  width: 1200,
  height: 630,
} as const;

export type PageRef = { locale: Locale; route: RouteKey };

export function absoluteUrl(path: string): string {
  return new URL(path, siteUrl).toString();
}

export function pageUrl({ locale, route }: PageRef): string {
  return absoluteUrl(routeHref(route, locale));
}

const openGraphLocales: Record<Locale, { current: string; alternate: string }> = {
  vi: { current: "vi_VN", alternate: "en_US" },
  en: { current: "en_US", alternate: "vi_VN" },
};

type PageMetadataOptions = {
  page: PageRef;
  title: string;
  description: string;
  index?: boolean;
  imageAlt: string;
};

export function pageMetadata({
  page,
  title,
  description,
  index = true,
  imageAlt,
}: PageMetadataOptions): Metadata {
  const { locale, route } = page;
  const canonical = routeHref(route, locale);
  const openGraphLocale = openGraphLocales[locale];
  // Preview deployments are public but must not compete with the production URLs.
  const indexable = index && process.env.VERCEL_ENV !== "preview";

  return {
    title,
    description,
    alternates: {
      canonical,
      languages: languageAlternates(route),
    },
    robots: indexable ? { index: true, follow: true } : { index: false, follow: false },
    openGraph: {
      type: "website",
      locale: openGraphLocale.current,
      alternateLocale: openGraphLocale.alternate,
      siteName: "Tallylane",
      title,
      description,
      url: canonical,
      images: [
        {
          url: ogImage.path,
          width: ogImage.width,
          height: ogImage.height,
          alt: imageAlt,
        },
      ],
    },
    twitter: {
      card: "summary_large_image",
      title,
      description,
      images: [ogImage.path],
    },
  };
}
