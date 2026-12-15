import { PrivacyPage } from "../../../landing/privacy-page";
import { getDictionary } from "../../../landing/i18n";
import { pageMetadata } from "../../../landing/seo";

const dict = getDictionary("en");

export const metadata = pageMetadata({
  locale: "en",
  route: "privacy",
  title: `${dict.privacy.title} | ${dict.brand}`,
  description: dict.privacy.scope,
  index: false,
  imageAlt: `${dict.privacy.title} | ${dict.brand}`,
});

export default function Page() {
  return <PrivacyPage locale="en" />;
}
