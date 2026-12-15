import Image from "next/image";
import Link from "next/link";
import { FeatureMotion } from "./feature-motion";
import { getDictionary, routeHref, type Locale } from "./i18n";
import { ScrollReveal } from "./scroll-reveal";
import { Brand, LanguageSwitch, SkipLink } from "./site-chrome";
import { StructuredData } from "./structured-data";

export function FeaturesPage({ locale }: { locale: Locale }) {
  const dict = getDictionary(locale);
  const copy = dict.features;
  const lang = locale === "en" ? "en" : undefined;

  return (
    <>
      <SkipLink dict={dict} />
      <header id="top" className="site-header shell" lang={lang}>
        <Link className="brand" href={routeHref("home", locale)} prefetch={false}>
          <Image src="/tallylane.png" unoptimized alt="" width={34} height={34} />
          <span>{dict.brand}</span>
        </Link>
        <nav aria-label={dict.navigation}>
          <Link className="button" href={routeHref("home", locale)} prefetch={false}>
            {dict.home}
          </Link>
          <Link
            className="button button-quiet"
            href={`${routeHref("home", locale)}#video-demo`}
            prefetch={false}
          >
            {dict.demoAction}
          </Link>
          <LanguageSwitch locale={locale} route="features" dict={dict} />
        </nav>
      </header>

      <main id="main" lang={lang} className="shell pb-(--section-gap)" tabIndex={-1}>
        <header className="mx-auto max-w-2xl py-(--section-gap) text-center">
          <h1 className="text-(length:--hero-size) leading-(--hero-leading) font-(--weight-display) tracking-(--tracking-display) text-balance">
            {copy.headline}
          </h1>
          <p className="mx-auto mt-(--space-4) max-w-lg text-pretty text-(--muted)">
            {copy.description}
          </p>
        </header>

        <div className="grid gap-(--space-4) sm:grid-cols-2 md:gap-(--space-6)">
          {copy.examples.map(({ id, title, description, alt }) => (
            <article
              key={id}
              aria-labelledby={`feature-${id}`}
              data-scroll-reveal
              className="grid grid-rows-[auto_1fr_auto] gap-(--space-3) rounded-(--radius-stage) border border-(--line) bg-(--surface) p-(--space-4) md:p-(--space-5)"
            >
              <h2
                id={`feature-${id}`}
                className="text-xl font-(--weight-display) tracking-(--tracking-display)"
              >
                {title}
              </h2>
              <p className="text-sm text-pretty text-(--muted)">{description}</p>
              <FeatureMotion id={id} title={title} alt={alt} copy={copy} />
            </article>
          ))}
        </div>
        <ScrollReveal />
      </main>

      <footer className="site-footer shell" lang={lang}>
        <Brand href={routeHref("home", locale)} label={dict.brand} />
        <Link href={routeHref("privacy", locale)}>{dict.privacy.title}</Link>
        <a className="back-to-top" href="#top">
          {dict.backToTop} <span aria-hidden="true">↑</span>
        </a>
      </footer>

      <StructuredData locale={locale} route="features" />
    </>
  );
}
