import { getDictionary, type Dictionary } from "./i18n";
import { absoluteUrl, pageUrl, siteUrl, type PageRef } from "./seo";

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

function faqPage(dict: Dictionary, page: PageRef, url: string): JsonLdNode {
  return {
    "@type": "FAQPage",
    "@id": `${url}#faq`,
    url,
    inLanguage: page.locale,
    mainEntity: dict.faq.items.map(({ question, answer }) => ({
      "@type": "Question",
      name: question,
      acceptedAnswer: { "@type": "Answer", text: answer },
    })),
  };
}

function videoObject(dict: Dictionary, url: string): JsonLdNode {
  return {
    "@type": "VideoObject",
    "@id": `${url}#demo-video`,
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

function breadcrumb(page: PageRef, dict: Dictionary): JsonLdNode {
  const url = pageUrl(page);
  return {
    "@type": "BreadcrumbList",
    "@id": `${url}#breadcrumb`,
    itemListElement: [
      {
        "@type": "ListItem",
        position: 1,
        name: dict.home,
        item: pageUrl({ locale: page.locale, route: "home" }),
      },
      {
        "@type": "ListItem",
        position: 2,
        name: page.route === "features" ? dict.features.title : dict.privacy.title,
        item: url,
      },
    ],
  };
}

export function buildStructuredData({
  page,
  dict,
}: {
  page: PageRef;
  dict: Dictionary;
}): JsonLdNode {
  const url = pageUrl(page);
  const graph: JsonLdNode[] = [organization(dict), webSite(dict), softwareApplication(dict)];

  if (page.route === "home") {
    graph.push(faqPage(dict, page, url), videoObject(dict, url));
  } else {
    graph.push(breadcrumb(page, dict));
  }

  return { "@context": "https://schema.org", "@graph": graph };
}

export function StructuredData({ page }: { page: PageRef }) {
  const dict = getDictionary(page.locale);
  const data = buildStructuredData({ page, dict });

  return (
    <script
      type="application/ld+json"
      dangerouslySetInnerHTML={{ __html: JSON.stringify(data).replace(/</g, "\\u003c") }}
    />
  );
}
