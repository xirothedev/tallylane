import Ajv2020 from "ajv/dist/2020";
import addFormats from "ajv-formats";
import schema from "../../../../docs/handoffs/release-data.schema.v1.json";

const ajv = new Ajv2020({ allErrors: true });
addFormats(ajv);
const validate = ajv.compile(schema);

export function assertReleaseData(data: unknown): void {
  if (!validate(data)) {
    throw new Error(`Invalid release-data.v1.json: ${ajv.errorsText(validate.errors)}`);
  }
}
