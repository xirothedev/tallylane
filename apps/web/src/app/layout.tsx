import type { Metadata } from "next";
import type { ReactNode } from "react";
import { vi } from "../landing/vi";
import "./globals.css";

export const metadata: Metadata = {
  title: vi.metadata.title,
  description: vi.metadata.description,
  openGraph: {
    type: "website",
    locale: "vi_VN",
    siteName: vi.brand,
    title: vi.metadata.title,
    description: vi.metadata.description,
  },
  robots: { index: false, follow: false },
  icons: { icon: "/tallylane.png", apple: "/tallylane.png" },
};

export default function RootLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="vi">
      <body>{children}</body>
    </html>
  );
}
