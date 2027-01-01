import Foundation

// Fixed-case, on-device-only evaluation on the Mac. No arguments select data: the
// input is always SyntheticDailyFeed.fixtures. Output is JSON on stdout.
// Usage: TallylaneAFMEvaluation [repetitions 1...5] [greedy|default]

guard #available(macOS 27.0, *) else {
  print("{\"onDeviceInferenceAttempted\":false,\"status\":\"osTooOld\"}")
  exit(0)
}
let args = CommandLine.arguments
let repetitions = args.count > 1 ? Int(args[1]) ?? 0 : 1
let greedy = args.count > 2 && args[2] == "greedy"
do {
  let report = try await SyntheticFoundationModelExperiment.run(
    client: SyntheticFoundationModelOnDeviceClient(
      modelChoice: .general, instructionLanguage: .vietnamese),
    repetitions: repetitions, greedy: greedy)
  let data = try JSONSerialization.data(
    withJSONObject: report.jsonObject(), options: [.prettyPrinted, .sortedKeys])
  FileHandle.standardOutput.write(data)
  FileHandle.standardOutput.write(Data("\n".utf8))
} catch {
  FileHandle.standardError.write(Data("experiment error: \(error)\n".utf8))
  exit(1)
}
