import type { Metadata } from "next";
import type { ReactNode } from "react";
import "../globals.css";
import { siteMetadata } from "../site-metadata";

export const metadata: Metadata = siteMetadata;

export default function VietnameseLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="vi">
      <body>{children}</body>
    </html>
  );
}
