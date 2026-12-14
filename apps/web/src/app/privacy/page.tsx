import type { Metadata } from "next";
import Link from "next/link";
import { vi } from "../../landing/vi";

export const metadata: Metadata = {
  title: `${vi.privacy.title} | ${vi.brand}`,
  description: vi.privacy.scope,
};

export default function PrivacyPage() {
  return (
    <main className="privacy-page shell">
      <header>
        <h1>{vi.privacy.title}</h1>
        <p>{vi.privacy.scope}</p>
      </header>
      {vi.privacy.sections.map(({ title, body }) => (
        <section key={title}>
          <h2>{title}</h2>
          <p>{body}</p>
        </section>
      ))}
      <Link className="button button-quiet" href="/">
        {vi.privacy.home}
      </Link>
    </main>
  );
}
