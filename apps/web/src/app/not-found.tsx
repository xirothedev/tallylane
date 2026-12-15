import Link from "next/link";
import { vi } from "../landing/locales/vi";

export default function NotFound() {
  return (
    <main className="not-found shell">
      <p className="not-found-code">404</p>
      <h1>{vi.notFound.title}</h1>
      <p>{vi.notFound.description}</p>
      <Link className="button button-primary" href="/">
        {vi.notFound.home}
      </Link>
    </main>
  );
}
