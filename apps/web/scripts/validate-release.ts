import releaseData from "../../../docs/handoffs/release-data.v1.json";
import { assertReleaseData } from "../src/landing/release-validation";

assertReleaseData(releaseData);
