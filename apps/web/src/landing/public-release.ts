import bundle from "../../../../docs/handoffs/release-data.v1.json";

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
