export type RedactionLabel =
  | "person"
  | "email"
  | "phone"
  | "address"
  | "idNumber"
  | "financial"
  | "organization"
  | "username"
  | "url"
  | "dateOfBirth"
  | "secret"
  | "amount"
  | "bankAccount"
  | "card"
  | "other";

export type SpanSource = "deterministic" | "model";

/** Offsets are UTF-16 code units, like JavaScript string indices. */
export interface DetectedSpan {
  start: number;
  end: number;
  label: RedactionLabel;
  source: SpanSource;
}

export function mapNewmeanLabel(label: string): RedactionLabel {
  switch (label.toLowerCase()) {
    case "person":
    case "person_l2":
      return "person";
    case "email":
      return "email";
    case "phone":
      return "phone";
    case "address":
      return "address";
    case "id_number":
      return "idNumber";
    case "financial":
      return "financial";
    case "org":
      return "organization";
    case "username":
      return "username";
    case "url":
    case "url_l2":
      return "url";
    case "date_of_birth":
      return "dateOfBirth";
    case "secret":
      return "secret";
    default:
      return "other";
  }
}
