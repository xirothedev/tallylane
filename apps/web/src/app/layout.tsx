import type { Metadata } from "next";
import type { ReactNode } from "react";
import { vi } from "../landing/locales/vi";
import { siteUrl } from "../landing/seo";
import "./globals.css";

export const metadata: Metadata = {
  metadataBase: new URL(siteUrl),
  title: vi.metadata.title,
  description: vi.metadata.description,
  applicationName: vi.brand,
  icons: { icon: "/tallylane.png", apple: "/tallylane.png" },
};

export default function RootLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="vi">
      <body>{children}</body>
    </html>
  );
}
