import Image from "next/image";
import Link from "next/link";
import { alternateLocale, routeHref, type Dictionary, type Locale, type RouteKey } from "./i18n";

export function Brand({ href, label }: { href: string; label: string }) {
  return (
    <a className="brand" href={href}>
      <Image src="/tallylane.png" unoptimized alt="" width={34} height={34} />
      <span>{label}</span>
    </a>
  );
}

export function SkipLink({ dict }: { dict: Dictionary }) {
  return (
    <a className="skip-link" href="#main">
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
