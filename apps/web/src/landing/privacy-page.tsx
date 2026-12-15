import Link from "next/link";
import { getDictionary, routeHref, type Locale } from "./i18n";
import { StructuredData } from "./structured-data";

export function PrivacyPage({ locale }: { locale: Locale }) {
  const dict = getDictionary(locale);
  const lang = locale === "en" ? "en" : undefined;

  return (
    <>
      <main id="main" lang={lang} className="privacy-page shell">
        <header>
          <h1>{dict.privacy.title}</h1>
          <p>{dict.privacy.scope}</p>
        </header>
        {dict.privacy.sections.map(({ title, body }) => (
          <section key={title}>
            <h2>{title}</h2>
            <p>{body}</p>
          </section>
        ))}
        <Link className="button button-quiet" href={routeHref("home", locale)}>
          {dict.privacy.home}
        </Link>
      </main>
      <StructuredData locale={locale} route="privacy" />
    </>
  );
}
