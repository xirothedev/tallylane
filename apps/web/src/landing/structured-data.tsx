import { getDictionary, routeHref, type Dictionary, type Locale, type RouteKey } from "./i18n";
import { absoluteUrl, siteUrl } from "./seo";

type JsonLdNode = Record<string, unknown>;

function organization(dict: Dictionary): JsonLdNode {
  return {
    "@type": "Organization",
    "@id": `${siteUrl}/#organization`,
    name: dict.brand,
    url: siteUrl,
    logo: absoluteUrl("/tallylane.png"),
  };
}

function webSite(dict: Dictionary): JsonLdNode {
  return {
    "@type": "WebSite",
    "@id": `${siteUrl}/#website`,
    name: dict.brand,
    url: siteUrl,
    inLanguage: ["vi", "en"],
    publisher: { "@id": `${siteUrl}/#organization` },
  };
}

function softwareApplication(dict: Dictionary): JsonLdNode {
  return {
    "@type": "SoftwareApplication",
    "@id": `${siteUrl}/#app`,
    name: dict.brand,
    applicationCategory: "FinanceApplication",
    operatingSystem: "iOS, iPadOS",
    url: siteUrl,
    description: dict.metadata.description,
    image: absoluteUrl("/tallylane.png"),
    publisher: { "@id": `${siteUrl}/#organization` },
  };
}

function faqPage(dict: Dictionary, locale: Locale, pageUrl: string): JsonLdNode {
  return {
    "@type": "FAQPage",
    "@id": `${pageUrl}#faq`,
    url: pageUrl,
    inLanguage: locale,
    mainEntity: dict.faq.items.map(({ question, answer }) => ({
      "@type": "Question",
      name: question,
      acceptedAnswer: { "@type": "Answer", text: answer },
    })),
  };
}

function videoObject(dict: Dictionary, pageUrl: string): JsonLdNode {
  return {
    "@type": "VideoObject",
    "@id": `${pageUrl}#demo-video`,
    name: dict.demo.title,
    description: dict.hero.description,
    thumbnailUrl: absoluteUrl("/media/tallylane-product-demo-poster.webp"),
    contentUrl: absoluteUrl("/media/tallylane-product-demo.mp4"),
    // The demo video's last change in the repository (docs/demo/README.md).
    uploadDate: "2026-12-14",
    duration: "PT74.5S",
    inLanguage: "vi",
  };
}

function breadcrumb(route: RouteKey, locale: Locale, dict: Dictionary): JsonLdNode {
  const pageUrl = absoluteUrl(routeHref(route, locale));
  return {
    "@type": "BreadcrumbList",
    "@id": `${pageUrl}#breadcrumb`,
    itemListElement: [
      {
        "@type": "ListItem",
        position: 1,
        name: dict.home,
        item: absoluteUrl(routeHref("home", locale)),
      },
      {
        "@type": "ListItem",
        position: 2,
        name: route === "features" ? dict.features.title : dict.privacy.title,
        item: pageUrl,
      },
    ],
  };
}

export function buildStructuredData({
  locale,
  route,
  dict,
}: {
  locale: Locale;
  route: RouteKey;
  dict: Dictionary;
}): JsonLdNode {
  const pageUrl = absoluteUrl(routeHref(route, locale));
  const graph: JsonLdNode[] = [organization(dict), webSite(dict), softwareApplication(dict)];

  if (route === "home") {
    graph.push(faqPage(dict, locale, pageUrl), videoObject(dict, pageUrl));
  } else {
    graph.push(breadcrumb(route, locale, dict));
  }

  return { "@context": "https://schema.org", "@graph": graph };
}

export function StructuredData({ locale, route }: { locale: Locale; route: RouteKey }) {
  const dict = getDictionary(locale);
  const data = buildStructuredData({ locale, route, dict });

  return (
    <script
      type="application/ld+json"
      dangerouslySetInnerHTML={{ __html: JSON.stringify(data).replace(/</g, "\\u003c") }}
    />
  );
}
