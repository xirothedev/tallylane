#if DEBUG && canImport(FoundationModels) && (os(macOS) || targetEnvironment(simulator))
  import Foundation
  import FoundationModels
  // The app target imports the prototype package; the standalone macOS harness
  // compiles the prototype sources into the same module.
  #if canImport(TallylanePrototype)
    import TallylanePrototype
  #endif

  /// One model tool whose argument is a JavaScript program.
  ///
  /// The program composes several broker-authorized synthetic calls inside one model turn, so the
  /// model pays for one tool call while the broker counts each inner call.
  @available(iOS 27.0, macOS 27.0, *)
  @Generable
  struct SyntheticCodeArguments {
    @Guide(
      description:
        "A JavaScript program, not JSON. It calls tool(name, jsonString) and ends in an expression."
    )
    var javascript: String
  }

  /// Logs each runCode call and enforces a model-call budget, so a model that keeps repairing
  /// cannot loop until the context overflows.
  ///
  /// The broker counts the inner calls; this log counts the outer ones.
  enum SyntheticRunCodeBudgetError: Error, Equatable {
    case modelToolBudgetExceeded
  }

  actor SyntheticRunCodeLog {
    struct Entry: Equatable {
      let program: String
      let output: String
      let brokerCalls: Int
      let acceptedTotal: Int?
    }

    private let budget: Int
    private(set) var entries: [Entry] = []

    init(budget: Int) {
      self.budget = budget
    }

    func run(_ program: String) throws -> String {
      // Throwing stops the session loop; returning text lets the model retry until
      // the context overflows.
      guard entries.count < budget else {
        throw SyntheticRunCodeBudgetError.modelToolBudgetExceeded
      }
      let outcome = SyntheticCodeRuntime.run(
        program, grants: [.list, .sum, .showTotal], maxCalls: 6)
      let output: String
      let brokerCalls: Int
      let acceptedTotal: Int?
      switch outcome {
      case .accepted(let total, let ids, _, let calls):
        acceptedTotal = total
        brokerCalls = calls
        output = "accepted total=\(total) ids=\(ids.joined(separator: ",")) brokerCalls=\(calls)"
      case .rejected(let calls):
        acceptedTotal = nil
        brokerCalls = calls
        // Give the model something to repair with; the bridge's own exception
        // text is not surfaced by the runtime.
        output =
          "rejected brokerCalls=\(calls). Use tool(\"list\", \"{}\") for records, then "
          + "tool(\"sum\", JSON.stringify({ids: ids})) and end with summed.total."
      }
      entries.append(
        Entry(
          program: program, output: output, brokerCalls: brokerCalls,
          acceptedTotal: acceptedTotal))
      return output
    }
  }

  @available(iOS 27.0, macOS 27.0, *)
  struct SyntheticRunCodeTool: Tool {
    let log: SyntheticRunCodeLog

    var name: String { "runCode" }
    var description: String {
      "Runs one JavaScript program that may call the synthetic tools list, sum and showTotal."
    }

    nonisolated func call(arguments: SyntheticCodeArguments) async throws -> String {
      try await log.run(arguments.javascript)
    }
  }

  /// One benchmark task.
  ///
  /// The expected total is checked against the runtime's broker-backed result, never against the
  /// model's text.
  @available(iOS 27.0, macOS 27.0, *)
  enum SyntheticCodeModeTask: String, CaseIterable {
    case sumAll
    case sumOnlyA
    case listThenSumB
    case showTotalAfterSumA

    var prompt: String {
      switch self {
      case .sumAll: "Tính tổng của tất cả bản ghi."
      case .sumOnlyA: "Tính tổng của bản ghi a."
      case .listThenSumB: "Liệt kê các bản ghi rồi tính tổng của bản ghi b."
      case .showTotalAfterSumA:
        "Tính tổng bản ghi a, sau đó lấy lại component tổng đã tính bằng showTotal."
      }
    }

    var expectedTotal: Int {
      switch self {
      case .sumAll: 200
      case .sumOnlyA: 120
      case .listThenSumB: 80
      case .showTotalAfterSumA: 120
      }
    }
  }

  @available(iOS 27.0, macOS 27.0, *)
  struct SyntheticCodeModeConfiguration {
    let id: String
    let usesWorkedExample: Bool
#if swift(>=6.4)
    let toolCallingMode: GenerationOptions.ToolCallingMode
#endif
    let modelToolBudget: Int

    var instructions: String {
      let base = """
        You solve tasks by writing one JavaScript program and calling runCode.
        Inside the program, tool(name, jsonString) is a synchronous host function.
        Available tools: list returns {records: [{id, amount}]}; \
        sum takes {ids: [String]} and returns {total}; \
        showTotal returns the last computed component.
        Never calculate amounts yourself and never write code in your answer.
        Call runCode, then answer with the total from the tool output.
        If runCode rejects your program, read the error and call it again with a fixed program.
        """
      guard usesWorkedExample else { return base }
      return base + """

        Pattern for summing all records:
        const listed = JSON.parse(tool("list", "{}"));
        const ids = listed.records.map((record) => record.id);
        const summed = JSON.parse(tool("sum", JSON.stringify({ ids: ids })));
        summed.total;
        """
    }
  }

#if swift(>=6.4)
  @available(iOS 27.0, macOS 27.0, *)
  struct SyntheticCodeProfile: LanguageModelSession.DynamicProfile {
    let configuration: SyntheticCodeModeConfiguration
    let log: SyntheticRunCodeLog

    var body: some LanguageModelSession.DynamicProfile {
      Profile {
        Instructions(configuration.instructions)
        SyntheticRunCodeTool(log: log)
      }
      .temperature(0.2)
      .maximumResponseTokens(384)
      .toolCallingMode(configuration.toolCallingMode)
    }
  }
#endif

  /// Bounded Code Mode benchmark.
  ///
  /// Every number comes from the runtime and the framework usage, not from the model's answer.
  @available(iOS 27.0, macOS 27.0, *)
  enum SyntheticCodeModeToolExperiment {
    struct RunResult: Equatable {
      let configuration: String
      let task: String
      let success: Bool
      let modelToolCalls: Int
      let logEntries: Int
      let brokerCalls: Int
      let usage: SyntheticFoundationModelExperiment.TokenUsage?
      let milliseconds: Int
      let answer: String
      let outputs: [String]
      let programs: [String]

      func jsonObject() -> [String: Any] {
        [
          "configuration": configuration, "task": task, "success": success,
          "modelToolCalls": modelToolCalls, "logEntries": logEntries,
          "brokerCalls": brokerCalls, "milliseconds": milliseconds,
          "inputTokens": usage?.inputTokens ?? 0, "cachedTokens": usage?.cachedTokens ?? 0,
          "outputTokens": usage?.outputTokens ?? 0,
          "answer": answer, "outputs": outputs, "programs": programs,
        ]
      }
    }

#if swift(>=6.4)
    static let configurations: [SyntheticCodeModeConfiguration] = [
      SyntheticCodeModeConfiguration(
        id: "allowed-example-budget2", usesWorkedExample: true, toolCallingMode: .allowed,
        modelToolBudget: 2),
      SyntheticCodeModeConfiguration(
        id: "allowed-noexample-budget2", usesWorkedExample: false, toolCallingMode: .allowed,
        modelToolBudget: 2),
    ]
#else
    static let configurations: [SyntheticCodeModeConfiguration] = []
#endif

    static func run(
      configurations: [SyntheticCodeModeConfiguration] = configurations,
      tasks: [SyntheticCodeModeTask] = SyntheticCodeModeTask.allCases,
      repetitions: Int = 1
    ) async -> [RunResult] {
      var results: [RunResult] = []
      for configuration in configurations {
        for task in tasks {
          for _ in 0..<repetitions {
            let log = SyntheticRunCodeLog(budget: configuration.modelToolBudget)
            let session = LanguageModelSession(
              profile: SyntheticCodeProfile(configuration: configuration, log: log))
            let start = ProcessInfo.processInfo.systemUptime
            var answer = ""
            var usage: SyntheticFoundationModelExperiment.TokenUsage?
            do {
              let response = try await session.respond(to: task.prompt)
              answer = response.content
              usage = SyntheticFoundationModelExperiment.TokenUsage(
                inputTokens: response.usage.input.totalTokenCount,
                cachedTokens: response.usage.input.cachedTokenCount,
                outputTokens: response.usage.output.totalTokenCount)
            } catch {
              answer = "error: \(error)"
            }
            let milliseconds = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            let entries = await log.entries
            let modelToolCalls = session.transcript.reduce(0) { count, entry in
              if case .toolCalls(let calls) = entry {
                return count + calls.reduce(0) { count, _ in count + 1 }
              }
              return count
            }
            results.append(
              RunResult(
                configuration: configuration.id, task: task.rawValue,
                success: entries.contains { $0.acceptedTotal == task.expectedTotal },
                modelToolCalls: modelToolCalls, logEntries: entries.count,
                brokerCalls: entries.reduce(0) { $0 + $1.brokerCalls }, usage: usage,
                milliseconds: milliseconds, answer: answer,
                outputs: entries.map(\.output), programs: entries.map(\.program)))
          }
        }
      }
      return results
    }
  }
#endif
