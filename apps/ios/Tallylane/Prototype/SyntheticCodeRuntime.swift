#if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
  import CodeModeBridge
  import Foundation

  /// Runs only synthetic fixtures.
  ///
  /// This in-process interpreter is not a security boundary.
  public enum SyntheticCodeRuntime {
    /// Result of one synthetic interpreter run.
    public enum Outcome: Equatable, Sendable {
      case accepted(
        total: Int, sourceIDs: [String], components: [SyntheticCodeBroker.TotalComponent],
        calls: Int)
      case rejected(calls: Int)
    }

    /// Run.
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
      let result = Int(String(bytes: resultBytes, encoding: .utf8) ?? "")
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

  // The C callback signature fixes the arity; it cannot be split.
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
    guard
      let request = acceptedRequest(
        CallbackArgs(
          gate: gate, name: name, nameLength: nameLength, argument: argument,
          argumentLength: argumentLength, output: output))
    else { return -1 }
    guard let response = toolResponse(gate: gate, tool: request.tool, payload: request.payload)
    else { return -1 }
    return writeResponse(response, output: request.output, capacity: capacity, gate: gate)
  }

  private struct ToolRequest {
    let tool: String
    let payload: [String: Any]
    let output: UnsafeMutablePointer<CChar>
  }

  private struct CallbackArgs {
    let gate: CodeGate
    let name: UnsafePointer<CChar>?
    let nameLength: Int
    let argument: UnsafePointer<CChar>?
    let argumentLength: Int
    let output: UnsafeMutablePointer<CChar>?
  }

  private func acceptedRequest(_ args: CallbackArgs) -> ToolRequest? {
    let gate = args.gate
    guard !gate.denied, gate.calls <= gate.maxCalls,
      let name = args.name, let argument = args.argument, let output = args.output,
      args.nameLength > 0, args.nameLength <= 32, args.argumentLength <= 1_024,
      let tool = String(
        bytes: UnsafeBufferPointer(start: name, count: args.nameLength).map {
          UInt8(bitPattern: $0)
        },
        encoding: .utf8)
    else {
      gate.denied = true
      return nil
    }
    guard let payload = decodedPayload(argument: argument, argumentLength: args.argumentLength)
    else {
      gate.denied = true
      return nil
    }
    return ToolRequest(tool: tool, payload: payload, output: output)
  }

  private func decodedPayload(argument: UnsafePointer<CChar>, argumentLength: Int) -> [String: Any]?
  {
    // An empty argument string means "no arguments"; models often emit "" where
    // the host expects "{}". Normalize instead of denying the call.
    let rawArguments =
      String(
        bytes: UnsafeBufferPointer(start: argument, count: argumentLength).map {
          UInt8(bitPattern: $0)
        }, encoding: .utf8) ?? ""
    let argumentText = rawArguments.isEmpty ? "{}" : rawArguments
    return try? JSONSerialization.jsonObject(with: Data(argumentText.utf8)) as? [String: Any]
  }

  private func toolResponse(
    gate: CodeGate, tool: String, payload: [String: Any]
  ) -> [String: Any]? {
    switch tool {
    case "list":
      return listResponse(gate: gate, payload: payload)
    case "sum":
      return sumResponse(gate: gate, payload: payload)
    case "show_total":
      return showTotalResponse(gate: gate, payload: payload)
    default:
      gate.denied = true
      return nil
    }
  }

  private func listResponse(gate: CodeGate, payload: [String: Any]) -> [String: Any]? {
    guard payload.isEmpty, case .records(let records) = try? gate.broker.call(.list) else {
      gate.denied = true
      return nil
    }
    return ["records": records.map { ["id": $0.id, "amount": $0.amount] }]
  }

  private func sumResponse(gate: CodeGate, payload: [String: Any]) -> [String: Any]? {
    guard Set(payload.keys) == ["ids"], let ids = payload["ids"] as? [String],
      case .total(let total) = try? gate.broker.call(.sum(ids: ids))
    else {
      gate.denied = true
      return nil
    }
    gate.total = total
    gate.sourceIDs = ids
    return ["total": total]
  }

  private func showTotalResponse(gate: CodeGate, payload: [String: Any]) -> [String: Any]? {
    guard payload.isEmpty, case .component(let component) = try? gate.broker.call(.showTotal)
    else {
      gate.denied = true
      return nil
    }
    gate.components.append(component)
    return ["accepted": true]
  }

  private func writeResponse(
    _ response: [String: Any], output: UnsafeMutablePointer<CChar>, capacity: Int, gate: CodeGate
  ) -> Int32 {
    guard let bytes = try? JSONSerialization.data(withJSONObject: response), bytes.count < capacity
    else {
      gate.denied = true
      return -1
    }
    for (index, byte) in bytes.enumerated() { output[index] = CChar(bitPattern: byte) }
    return Int32(bytes.count)
  }
#endif
