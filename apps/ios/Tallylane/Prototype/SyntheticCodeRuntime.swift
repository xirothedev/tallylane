#if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
  import CodeModeBridge
  import Foundation

  /// Runs only synthetic fixtures. This in-process interpreter is not a security boundary.
  public enum SyntheticCodeRuntime {
    public enum Outcome: Equatable, Sendable {
      case accepted(
        total: Int, sourceIDs: [String], components: [SyntheticCodeBroker.TotalComponent],
        calls: Int)
      case rejected(calls: Int)
    }

    public static func run(
      _ source: String, grants: Set<SyntheticCodeBroker.Tool>, maxCalls: Int = 8
    ) -> Outcome {
      let bytes = Array(source.utf8)
      guard bytes.count <= 4_096, !bytes.contains(0), (1...8).contains(maxCalls) else {
        return .rejected(calls: 0)
      }
      let gate = CodeGate(grants: grants, maxCalls: maxCalls)
      let opaque = Unmanaged.passUnretained(gate).toOpaque()
      var output = [CChar](repeating: 0, count: 1_024)
      let status = source.withCString { pointer in
        tl_code_run(pointer, bytes.count, codeTool, opaque, &output, 1_024)
      }
      let resultBytes = output.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
      let result = String(bytes: resultBytes, encoding: .utf8).flatMap(Int.init)
      guard status == 0, !gate.denied, let expected = gate.total, result == expected else {
        return .rejected(calls: gate.calls)
      }
      return .accepted(
        total: expected, sourceIDs: gate.sourceIDs, components: gate.components, calls: gate.calls)
    }
  }

  private final class CodeGate {
    var broker: SyntheticCodeBroker
    let maxCalls: Int
    var calls = 0
    var denied = false
    var total: Int?
    var sourceIDs: [String] = []
    var components: [SyntheticCodeBroker.TotalComponent] = []

    init(grants: Set<SyntheticCodeBroker.Tool>, maxCalls: Int) {
      broker = SyntheticCodeBroker(grants: grants, callLimit: maxCalls)
      self.maxCalls = maxCalls
    }
  }

  // The C bridge calls back with a fixed C signature, so this keeps those parameters.
  // swiftlint:disable:next function_parameter_count
  private func codeTool(
    _ opaque: UnsafeMutableRawPointer?,
    _ name: UnsafePointer<CChar>?, _ nameLength: Int,
    _ argument: UnsafePointer<CChar>?, _ argumentLength: Int,
    _ output: UnsafeMutablePointer<CChar>?, _ capacity: Int
  ) -> Int32 {
    guard let opaque else { return -1 }
    let gate = Unmanaged<CodeGate>.fromOpaque(opaque).takeUnretainedValue()
    gate.calls += 1
    guard !gate.denied, gate.calls <= gate.maxCalls,
      let name, let argument, let output, nameLength > 0, nameLength <= 32,
      argumentLength <= 1_024,
      let tool = String(
        bytes: UnsafeBufferPointer(start: name, count: nameLength).map { UInt8(bitPattern: $0) },
        encoding: .utf8)
    else {
      gate.denied = true
      return -1
    }
    // An empty argument string means "no arguments"; models often emit "" where
    // the host expects "{}". Normalize instead of denying the call.
    let rawArguments =
      String(
        bytes: UnsafeBufferPointer(start: argument, count: argumentLength).map {
          UInt8(bitPattern: $0)
        }, encoding: .utf8) ?? ""
    let argumentText = rawArguments.isEmpty ? "{}" : rawArguments
    guard let payload = try? JSONSerialization.jsonObject(with: Data(argumentText.utf8))
      as? [String: Any]
    else {
      gate.denied = true
      return -1
    }

    let response: [String: Any]
    switch tool {
    case "list":
      guard payload.isEmpty, case .records(let records) = try? gate.broker.call(.list) else {
        gate.denied = true
        return -1
      }
      response = ["records": records.map { ["id": $0.id, "amount": $0.amount] }]
    case "sum":
      guard Set(payload.keys) == ["ids"], let ids = payload["ids"] as? [String],
        case .total(let total) = try? gate.broker.call(.sum(ids: ids))
      else {
        gate.denied = true
        return -1
      }
      gate.total = total
      gate.sourceIDs = ids
      response = ["total": total]
    case "show_total":
      guard payload.isEmpty, case .component(let component) = try? gate.broker.call(.showTotal)
      else {
        gate.denied = true
        return -1
      }
      gate.components.append(component)
      response = ["accepted": true]
    default:
      gate.denied = true
      return -1
    }

    guard let bytes = try? JSONSerialization.data(withJSONObject: response), bytes.count < capacity
    else {
      gate.denied = true
      return -1
    }
    for (index, byte) in bytes.enumerated() { output[index] = CChar(bitPattern: byte) }
    return Int32(bytes.count)
  }
#endif
