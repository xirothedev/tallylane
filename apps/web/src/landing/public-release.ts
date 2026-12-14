import bundle from "../../../../docs/handoffs/release-data.v1.json";
import { vi } from "./vi";

type PublicReleaseData = {
  availability: "unverified" | "prerelease" | "available";
  release: { version: string; storeUrl: string } | null;
  platforms: ReadonlyArray<{
    os: "ios" | "ipados";
    minimumVersion: string;
  }>;
  features: ReadonlyArray<{
    id: string;
    status: "available" | "prerelease";
  }>;
};

// The web build and development entry points validate the committed bundle.
export const publicRelease = bundle as PublicReleaseData;

export function shouldLabelForecastPreview(data: PublicReleaseData) {
  if (data.availability !== "available") return true;

  const availableFeatureIds = new Set(
    data.features.filter((feature) => feature.status === "available").map((feature) => feature.id),
  );

  return Object.keys(vi.release.feature).some((id) => !availableFeatureIds.has(id));
}
