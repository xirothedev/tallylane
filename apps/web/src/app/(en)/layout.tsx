import type { Metadata } from "next";
import type { ReactNode } from "react";
import "../globals.css";
import { siteMetadata } from "../site-metadata";

export const metadata: Metadata = siteMetadata;

export default function EnglishLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
