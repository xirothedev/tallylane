import { LandingPage } from "../../landing/landing-page";
import { getDictionary } from "../../landing/i18n";
import { pageMetadata } from "../../landing/seo";

const dict = getDictionary("vi");

export const metadata = pageMetadata({
  page: { locale: "vi", route: "home" },
  title: dict.metadata.title,
  description: dict.metadata.description,
  imageAlt: dict.metadata.title,
});

export default function Home() {
  return <LandingPage locale="vi" />;
}
