import { FeaturesPage } from "../../../../landing/features-page";
import { getDictionary } from "../../../../landing/i18n";
import { pageMetadata } from "../../../../landing/seo";

const dict = getDictionary("en");

export const metadata = pageMetadata({
  page: { locale: "en", route: "features" },
  title: `${dict.features.title} | ${dict.brand}`,
  description: dict.features.description,
  imageAlt: `${dict.features.title} | ${dict.brand}`,
});

export default function Page() {
  return <FeaturesPage locale="en" />;
}
