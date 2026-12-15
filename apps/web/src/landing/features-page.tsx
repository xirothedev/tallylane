import Link from "next/link";
import { FeatureMotion } from "./feature-motion";
import { getDictionary, routeHref, type Locale } from "./i18n";
import { ScrollReveal } from "./scroll-reveal";
import { BrandLink, landmarkLang, SiteFooter, SiteHeader, SkipLink } from "./site-chrome";
import { StructuredData } from "./structured-data";

export function FeaturesPage({ locale }: { locale: Locale }) {
  const dict = getDictionary(locale);
  const copy = dict.features;
  const lang = landmarkLang(locale);

  return (
    <>
      <SkipLink dict={dict} locale={locale} />
      <SiteHeader
        locale={locale}
        route="features"
        dict={dict}
        brand={<BrandLink href={routeHref("home", locale)} label={dict.brand} />}
      >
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
      </SiteHeader>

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

      <SiteFooter
        locale={locale}
        dict={dict}
        brand={<BrandLink href={routeHref("home", locale)} label={dict.brand} />}
      />

      <StructuredData locale={locale} route="features" />
    </>
  );
}
