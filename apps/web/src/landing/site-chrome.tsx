import Image from "next/image";
import Link from "next/link";
import type { ReactNode } from "react";
import { alternateLocale, routeHref, type Dictionary, type Locale, type RouteKey } from "./i18n";

/**
 * The document keeps the Vietnamese default; English pages mark their
 * landmarks so assistive technology announces the right language.
 */
export function landmarkLang(locale: Locale): "en" | undefined {
  return locale === "en" ? "en" : undefined;
}

function BrandMark() {
  return <Image src="/tallylane.png" unoptimized alt="" width={34} height={34} />;
}

export function Brand({ href, label }: { href: string; label: string }) {
  return (
    <a className="brand" href={href}>
      <BrandMark />
      <span>{label}</span>
    </a>
  );
}

export function BrandLink({ href, label }: { href: string; label: string }) {
  return (
    <Link className="brand" href={href} prefetch={false}>
      <BrandMark />
      <span>{label}</span>
    </Link>
  );
}

export function SkipLink({ dict, locale }: { dict: Dictionary; locale: Locale }) {
  return (
    <a className="skip-link" href="#main" lang={landmarkLang(locale)}>
      {dict.skip}
    </a>
  );
}

export function LanguageSwitch({
  locale,
  route,
  dict,
}: {
  locale: Locale;
  route: RouteKey;
  dict: Dictionary;
}) {
  const target = alternateLocale(locale);
  const label = target === "en" ? dict.language.english : dict.language.vietnamese;

  return (
    <Link
      className="language-switch"
      href={routeHref(route, target)}
      hrefLang={target}
      lang={target}
      aria-label={`${dict.language.switchLabel}: ${label}`}
      prefetch={false}
    >
      {label}
    </Link>
  );
}

export function SiteHeader({
  locale,
  route,
  dict,
  brand,
  children,
}: {
  locale: Locale;
  route: RouteKey;
  dict: Dictionary;
  brand: ReactNode;
  children: ReactNode;
}) {
  return (
    <header id="top" className="site-header shell" lang={landmarkLang(locale)}>
      {brand}
      <nav aria-label={dict.navigation}>
        {children}
        <LanguageSwitch locale={locale} route={route} dict={dict} />
      </nav>
    </header>
  );
}

export function SiteFooter({
  locale,
  dict,
  brand,
}: {
  locale: Locale;
  dict: Dictionary;
  brand: ReactNode;
}) {
  return (
    <footer className="site-footer shell" lang={landmarkLang(locale)}>
      {brand}
      <Link href={routeHref("privacy", locale)}>{dict.privacy.title}</Link>
      <a className="back-to-top" href="#top">
        {dict.backToTop} <span aria-hidden="true">↑</span>
      </a>
    </footer>
  );
}
