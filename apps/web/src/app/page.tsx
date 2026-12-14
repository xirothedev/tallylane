import Image from "next/image";
import Link from "next/link";
import { ForecastPreview } from "../landing/forecast-preview";
import { ProductDemo } from "../landing/product-demo";
import { publicRelease, shouldLabelForecastPreview } from "../landing/public-release";
import { ScrollReveal } from "../landing/scroll-reveal";
import { vi } from "../landing/vi";

function Brand() {
  return (
    <a className="brand" href="#top">
      <Image src="/tallylane.png" unoptimized alt="" width={34} height={34} />
      <span>{vi.brand}</span>
    </a>
  );
}

function Availability() {
  const { availability, release, platforms, features } = publicRelease;
  const publishedFeatures = Object.entries(vi.release.feature).flatMap(([id, label]) => {
    const feature = features.find((entry) => entry.id === id);
    if (!feature || availability === "unverified") return [];
    if (feature.status === "available" && availability !== "available") return [];

    return [
      {
        id,
        label: feature.status === "prerelease" ? `${label} · ${vi.release.featurePreview}` : label,
      },
    ];
  });

  return (
    <section className="availability" aria-labelledby="availability-title" data-scroll-reveal>
      <h2 id="availability-title">{vi.release.title}</h2>
      <p>{vi.release.availability[availability]}</p>
      {availability !== "unverified" && platforms.length > 0 && (
        <ul>
          {platforms.map(({ os, minimumVersion }) => (
            <li key={os}>{vi.release.platform[os](minimumVersion)}</li>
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
          {vi.release.storeAction} <span aria-hidden="true">↗</span>
        </a>
      )}
    </section>
  );
}

export default function Home() {
  const isPreview = shouldLabelForecastPreview(publicRelease);

  return (
    <>
      <a className="skip-link" href="#main">
        {vi.skip}
      </a>
      <header id="top" className="site-header shell">
        <Brand />
        <nav aria-label={vi.navigation}>
          <Link className="button" href="/features" prefetch={false}>
            {vi.features.title}
          </Link>
          <a className="button button-quiet" href="#video-demo">
            {vi.demoAction}
          </a>
        </nav>
      </header>

      <main id="main" tabIndex={-1}>
        <section className="hero" aria-labelledby="hero-title">
          <div className="hero-copy shell">
            <h1 id="hero-title">
              {vi.hero.firstLine} <span className="whitespace-nowrap">{vi.hero.quantity}</span>{" "}
              {vi.hero.secondLine}
            </h1>
            <p className="hero-description">
              {isPreview ? vi.hero.previewDescription : vi.hero.description}
            </p>
            <div className="hero-actions">
              <a className="button button-primary" href="#du-bao-mau">
                {vi.forecastAction}
              </a>
              <a className="button hero-video-link" href="#video-demo">
                <span className="play-symbol" aria-hidden="true" /> {vi.demoAction}
              </a>
            </div>
          </div>
          <ProductDemo />
        </section>

        <div className="intro shell">
          <ForecastPreview />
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
                  alt={vi.hero.captureAlt}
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
            {vi.process.title}
          </h2>
          {/* oxlint-disable-next-line jsx-a11y/no-redundant-roles -- Safari omits list semantics when markers are removed. */}
          <ol role="list">
            {vi.process.steps.map((step) => (
              <li key={step.title} data-scroll-reveal>
                <h3>{step.title}</h3>
                <p>{step.description}</p>
              </li>
            ))}
          </ol>
        </section>

        <div className="lower-page shell">
          <section className="faq" aria-labelledby="faq-title" data-scroll-reveal>
            <h2 id="faq-title">{vi.faq.title}</h2>
            <div>
              {vi.faq.items.map(({ question, answer }) => (
                <details className="disclosure" key={question}>
                  <summary>{question}</summary>
                  <p>{answer}</p>
                </details>
              ))}
            </div>
          </section>
          <Availability />
        </div>
        <ScrollReveal />
      </main>

      <footer className="site-footer shell">
        <Brand />
        <Link href="/privacy">{vi.privacy.title}</Link>
        <a className="back-to-top" href="#top">
          {vi.backToTop} <span aria-hidden="true">↑</span>
        </a>
      </footer>
    </>
  );
}
