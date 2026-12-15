import Image from "next/image";
import Link from "next/link";
import { ForecastPreview } from "./forecast-preview";
import { getDictionary, routeHref, type Dictionary, type Locale } from "./i18n";
import { ProductDemo } from "./product-demo";
import { publicRelease, shouldLabelForecastPreview } from "./public-release";
import { ScrollReveal } from "./scroll-reveal";
import { Brand, LanguageSwitch, SkipLink } from "./site-chrome";
import { StructuredData } from "./structured-data";

function Availability({ dict }: { dict: Dictionary }) {
  const { availability, release, platforms, features } = publicRelease;
  const publishedFeatures = Object.entries(dict.release.feature).flatMap(([id, label]) => {
    const feature = features.find((entry) => entry.id === id);
    if (!feature || availability === "unverified") return [];
    if (feature.status === "available" && availability !== "available") return [];

    return [
      {
        id,
        label:
          feature.status === "prerelease" ? `${label} · ${dict.release.featurePreview}` : label,
      },
    ];
  });

  return (
    <section className="availability" aria-labelledby="availability-title" data-scroll-reveal>
      <h2 id="availability-title">{dict.release.title}</h2>
      <p>{dict.release.availability[availability]}</p>
      {availability !== "unverified" && platforms.length > 0 && (
        <ul>
          {platforms.map(({ os, minimumVersion }) => (
            <li key={os}>{dict.release.platform[os](minimumVersion)}</li>
          ))}
        </ul>
      )}
      {publishedFeatures.length > 0 && (
        <ul>
          {publishedFeatures.map(({ id, label }) => (
            <li key={id}>{label}</li>
          ))}
        </ul>
      )}
      {availability === "available" && release && (
        <a className="button button-primary" href={release.storeUrl}>
          {dict.release.storeAction} <span aria-hidden="true">↗</span>
        </a>
      )}
    </section>
  );
}

export function LandingPage({ locale }: { locale: Locale }) {
  const dict = getDictionary(locale);
  const isPreview = shouldLabelForecastPreview(publicRelease, Object.keys(dict.release.feature));
  const lang = locale === "en" ? "en" : undefined;

  return (
    <>
      <SkipLink dict={dict} />
      <header id="top" className="site-header shell" lang={lang}>
        <Brand href="#top" label={dict.brand} />
        <nav aria-label={dict.navigation}>
          <Link className="button" href={routeHref("features", locale)} prefetch={false}>
            {dict.features.title}
          </Link>
          <a className="button button-quiet" href="#video-demo">
            {dict.demoAction}
          </a>
          <LanguageSwitch locale={locale} route="home" dict={dict} />
        </nav>
      </header>

      <main id="main" lang={lang} tabIndex={-1}>
        <section className="hero" aria-labelledby="hero-title">
          <div className="hero-copy shell">
            <h1 id="hero-title">
              {dict.hero.firstLine} <span className="whitespace-nowrap">{dict.hero.quantity}</span>{" "}
              {dict.hero.secondLine}
            </h1>
            <p className="hero-description">
              {isPreview ? dict.hero.previewDescription : dict.hero.description}
            </p>
            <div className="hero-actions">
              <a className="button button-primary" href="#du-bao-mau">
                {dict.forecastAction}
              </a>
              <a className="button hero-video-link" href="#video-demo">
                <span className="play-symbol" aria-hidden="true" /> {dict.demoAction}
              </a>
            </div>
          </div>
          <ProductDemo copy={dict.demo} />
        </section>

        <div className="intro shell">
          <ForecastPreview dict={dict} />
          <div data-scroll-reveal>
            <div className="native-stage">
              <picture className="native-device">
                <source
                  media="(max-width: 799px)"
                  srcSet="/media/tallylane-forecast-iphone-600.webp 600w, /media/tallylane-forecast-iphone.webp 900w"
                  sizes="(max-width: 360px) 230px, 270px"
                />
                <Image
                  src="/media/tallylane-forecast-iphone.webp"
                  alt={dict.hero.captureAlt}
                  width={900}
                  height={1957}
                  unoptimized
                  loading="lazy"
                />
              </picture>
            </div>
          </div>
        </div>

        <section id="cach-hoat-dong" className="process shell" aria-labelledby="process-title">
          <h2 id="process-title" data-scroll-reveal>
            {dict.process.title}
          </h2>
          {/* oxlint-disable-next-line jsx-a11y/no-redundant-roles -- Safari omits list semantics when markers are removed. */}
          <ol role="list">
            {dict.process.steps.map((step) => (
              <li key={step.title} data-scroll-reveal>
                <h3>{step.title}</h3>
                <p>{step.description}</p>
              </li>
            ))}
          </ol>
        </section>

        <div className="lower-page shell">
          <section className="faq" aria-labelledby="faq-title" data-scroll-reveal>
            <h2 id="faq-title">{dict.faq.title}</h2>
            <div>
              {dict.faq.items.map(({ question, answer }) => (
                <details className="disclosure" key={question}>
                  <summary>{question}</summary>
                  <p>{answer}</p>
                </details>
              ))}
            </div>
          </section>
          <Availability dict={dict} />
        </div>
        <ScrollReveal />
      </main>

      <footer className="site-footer shell" lang={lang}>
        <Brand href="#top" label={dict.brand} />
        <Link href={routeHref("privacy", locale)}>{dict.privacy.title}</Link>
        <a className="back-to-top" href="#top">
          {dict.backToTop} <span aria-hidden="true">↑</span>
        </a>
      </footer>

      <StructuredData locale={locale} route="home" />
    </>
  );
}
