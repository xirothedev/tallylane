import type { Metadata } from "next";
import Image from "next/image";
import Link from "next/link";
import { FeatureMotion } from "../../landing/feature-motion";
import { ScrollReveal } from "../../landing/scroll-reveal";
import { vi } from "../../landing/vi";

const copy = vi.features;

export const metadata: Metadata = {
  title: `${copy.title} | ${vi.brand}`,
  description: copy.description,
  openGraph: {
    type: "website",
    locale: "vi_VN",
    siteName: vi.brand,
    title: `${copy.title} | ${vi.brand}`,
    description: copy.description,
  },
};

export default function FeaturesPage() {
  return (
    <>
      <a className="skip-link" href="#main">
        {vi.skip}
      </a>
      <header id="top" className="site-header shell">
        <Link className="brand" href="/">
          <Image src="/tallylane.png" unoptimized alt="" width={34} height={34} />
          <span>{vi.brand}</span>
        </Link>
        <nav aria-label={vi.navigation}>
          <Link className="button" href="/" prefetch={false}>
            {vi.home}
          </Link>
          <Link className="button button-quiet" href="/#video-demo" prefetch={false}>
            {vi.demoAction}
          </Link>
        </nav>
      </header>

      <main id="main" className="shell pb-(--section-gap)" tabIndex={-1}>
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
              <FeatureMotion id={id} title={title} alt={alt} />
            </article>
          ))}
        </div>
        <ScrollReveal />
      </main>

      <footer className="site-footer shell">
        <Link href="/privacy">{vi.privacy.title}</Link>
        <a className="back-to-top" href="#top">
          {vi.backToTop} <span aria-hidden="true">↑</span>
        </a>
      </footer>
    </>
  );
}
