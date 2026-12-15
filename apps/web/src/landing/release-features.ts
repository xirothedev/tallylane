export const featureIds = ["spending-forecast", "financial-suggestions"] as const;

export type FeatureId = (typeof featureIds)[number];
