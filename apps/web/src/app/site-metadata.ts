import type { Metadata } from "next";
import { siteUrl } from "../landing/seo";

export const siteMetadata: Metadata = {
  metadataBase: new URL(siteUrl),
  applicationName: "Tallylane",
  icons: { icon: "/tallylane.png", apple: "/tallylane.png" },
};
