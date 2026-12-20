/// Labels used in reversible redaction tokens.
///
/// Keep raw values stable: they appear inside tokens such as `{{p1:bankAccount}}`.
public enum RedactionLabel: String, Sendable, CaseIterable {
  case person
  case email
  case phone
  case address
  case idNumber
  case financial
  case organization
  case username
  case url
  case dateOfBirth
  case secret
  case amount
  case bankAccount
  case card
  case other

  /// Maps NewmeanPII labels (for example `person` or `url_L2`) onto ours.
  public init(newmeanLabel: String) {
    let label = newmeanLabel.lowercased()
    self = Self.personLabel(label) ?? Self.contactLabel(label) ?? .other
  }

  private static func personLabel(_ label: String) -> RedactionLabel? {
    switch label {
    case "person", "person_l2": .person
    case "email": .email
    case "phone": .phone
    case "address": .address
    case "id_number": .idNumber
    case "date_of_birth": .dateOfBirth
    default: nil
    }
  }

  private static func contactLabel(_ label: String) -> RedactionLabel? {
    switch label {
    case "financial": .financial
    case "org": .organization
    case "username": .username
    case "url", "url_l2": .url
    case "secret": .secret
    default: nil
    }
  }
}
