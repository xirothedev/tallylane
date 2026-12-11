/// Labels used in reversible redaction tokens. Keep raw values stable: they
/// appear inside tokens such as `{{p1:bankAccount}}`.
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
    switch newmeanLabel.lowercased() {
    case "person", "person_l2": self = .person
    case "email": self = .email
    case "phone": self = .phone
    case "address": self = .address
    case "id_number": self = .idNumber
    case "financial": self = .financial
    case "org": self = .organization
    case "username": self = .username
    case "url", "url_l2": self = .url
    case "date_of_birth": self = .dateOfBirth
    case "secret": self = .secret
    default: self = .other
    }
  }
}
