import Darwin
import Foundation

final class ProbeGate {
  var broker = SyntheticCodeBroker(grants: [.sum], callLimit: 3)
  var attempts = 0
  var brokerTotal: Int?
}

// The C bridge calls back with a fixed C signature.
// swiftlint:disable:next function_parameter_count
func probeTool(
  _ raw: UnsafeMutableRawPointer?,
  _ name: UnsafePointer<CChar>?, _ nameLength: Int,
  _ arg: UnsafePointer<CChar>?, _ argLength: Int,
  _ output: UnsafeMutablePointer<CChar>?, _ capacity: Int
) -> Int32 {
  guard let raw else { return -1 }
  let gate = Unmanaged<ProbeGate>.fromOpaque(raw).takeUnretainedValue()
  gate.attempts += 1
  guard gate.attempts <= 3, let name, let arg, let output,
    nameLength > 0, nameLength <= 32, argLength > 0, argLength <= 1024,
    let tool = String(
      bytes: UnsafeBufferPointer(start: name, count: nameLength).map { UInt8(bitPattern: $0) },
      encoding: .utf8),
    tool == "sum",
    let object = try? JSONSerialization.jsonObject(with: Data(bytes: arg, count: argLength))
      as? [String: Any],
    Set(object.keys) == ["ids"], let ids = object["ids"] as? [String],
    case .total(let total) = try? gate.broker.call(.sum(ids: ids))
  else { return -1 }
  gate.brokerTotal = total
  let bytes = Array("{\"total\":\(total)}".utf8)
  guard bytes.count < capacity else { return -1 }
  for (index, byte) in bytes.enumerated() { output[index] = CChar(bitPattern: byte) }
  return Int32(bytes.count)
}

@main
struct Probe {
  static func main() throws {
    let data = try FileHandle.standardInput.read(upToCount: 4097) ?? Data()
    guard data.count <= 4096, let source = String(data: data, encoding: .utf8),
      !source.utf8.contains(0)
    else {
      print("invalid-source")
      exit(2)
    }
    let gate = ProbeGate()
    let opaque = Unmanaged.passUnretained(gate).toOpaque()
    var result = [CChar](repeating: 0, count: 1024)
    let status = source.withCString { ptr in
      quick_run(ptr, data.count, probeTool, opaque, &result, 1024)
    }
    print("attempts=\(gate.attempts) status=\(status)")
    if status == 0 {
      let bytes = result.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
      let value = String(bytes: bytes, encoding: .utf8) ?? ""
      guard let brokerTotal = gate.brokerTotal, value == String(brokerTotal) else {
        print("validation=failed")
        exit(1)
      }
      print("result=\(value)")
    } else {
      exit(1)
    }
  }
}
