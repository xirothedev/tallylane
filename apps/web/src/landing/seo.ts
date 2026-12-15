import type { Metadata } from "next";
import { languageAlternates, routeHref, type Locale, type RouteKey } from "./i18n";

export const siteUrl = "https://tallylane.resonance.io.vn";

export const ogImage = {
  path: "/og.png",
  width: 1200,
  height: 630,
} as const;

export function absoluteUrl(path: string): string {
  return new URL(path, siteUrl).toString();
}

type PageMetadataOptions = {
  locale: Locale;
  route: RouteKey;
  title: string;
  description: string;
  index?: boolean;
  imageAlt: string;
};

export function pageMetadata({
  locale,
  route,
  title,
  description,
  index = true,
  imageAlt,
}: PageMetadataOptions): Metadata {
  const canonical = routeHref(route, locale);
  const openGraphLocale = locale === "vi" ? "vi_VN" : "en_US";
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
      locale: openGraphLocale,
      alternateLocale: locale === "vi" ? "en_US" : "vi_VN",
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
