import Image from "next/image";
import { ForecastPreview } from "../landing/forecast-preview";
import { publicRelease, shouldLabelForecastPreview } from "../landing/public-release";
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
    <section className="availability" aria-labelledby="availability-title">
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
          <a className="nav-walkthrough" href="#cach-hoat-dong">
            {vi.walkthrough}
          </a>
          <a className="button button-quiet" href="#du-bao-mau">
            {vi.forecastAction}
          </a>
        </nav>
      </header>

      <main id="main" tabIndex={-1}>
        <div className="intro">
          <section className="hero shell" aria-labelledby="hero-title">
            {isPreview && (
              <p className="preview-label">
                <span aria-hidden="true" />
                {vi.preview}
              </p>
            )}
            <h1 id="hero-title">
              {vi.hero.firstLine} <span>{vi.hero.secondLine}</span>
            </h1>
            <p className="hero-description">
              {isPreview ? vi.hero.previewDescription : vi.hero.description}
            </p>
            <a className="button button-primary" href="#du-bao-mau">
              {vi.forecastAction} <span aria-hidden="true">↓</span>
            </a>
          </section>
          <ForecastPreview />
        </div>

        <section id="cach-hoat-dong" className="process shell" aria-labelledby="process-title">
          <h2 id="process-title">{vi.process.title}</h2>
          {/* oxlint-disable-next-line jsx-a11y/no-redundant-roles -- Safari omits list semantics when markers are removed. */}
          <ol role="list">
            {vi.process.steps.map((step) => (
              <li key={step.title}>
                <h3>{step.title}</h3>
                <p>{step.description}</p>
              </li>
            ))}
          </ol>
        </section>

        <div className="lower-page shell">
          <section className="faq" aria-labelledby="faq-title">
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
      </main>

      <footer className="site-footer shell">
        <Brand />
        <a className="back-to-top" href="#top">
          {vi.backToTop} <span aria-hidden="true">↑</span>
        </a>
      </footer>
    </>
  );
}
