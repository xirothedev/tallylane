import Foundation

/// One server-sent event, before it is decoded into an Automation event.
nonisolated struct AutomationServerEvent: Equatable, Sendable {
  let name: String
  let data: Data
}

/// Incrementally parses server-sent events from a line stream.
nonisolated struct AutomationEventParser: Sendable {
  private var name = ""
  private var data: [String] = []

  mutating func consume(_ rawLine: String) -> AutomationServerEvent? {
    let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
    if line.isEmpty {
      guard !data.isEmpty else {
        name = ""
        return nil
      }
      let event = AutomationServerEvent(
        name: name.isEmpty ? "message" : name,
        data: Data(data.joined(separator: "\n").utf8)
      )
      name = ""
      data = []
      return event
    }
    if line.hasPrefix(":") { return nil }
    let field: Substring
    var value: Substring
    if let separator = line.firstIndex(of: ":") {
      field = line[..<separator]
      value = line[line.index(after: separator)...]
      if value.hasPrefix(" ") { value = value.dropFirst() }
    } else {
      field = Substring(line)
      value = ""
    }
    switch field {
    case "event": name = String(value)
    case "data": data.append(String(value))
    default: break
    }
    return nil
  }
}

nonisolated enum AutomationStreamError: Error, Equatable {
  case unauthorized
  case unavailable
  case http(Int)
}

nonisolated protocol AccessTokenProviding: Sendable {
  func accessToken() async throws -> String
}

nonisolated protocol AutomationEventTransport: Sendable {
  func events(for request: URLRequest) -> AsyncThrowingStream<AutomationServerEvent, Error>
}

nonisolated protocol AutomationEventStreaming: Sendable {
  func events(_ request: CloudAutomationRequest) -> AsyncThrowingStream<
    CloudAutomationStreamEvent, Error
  >
}

/// Streams the Automation draft endpoint as typed events.
nonisolated struct AutomationStreamClient: Sendable {
  let baseURL: URL
  let tokens: any AccessTokenProviding
  let transport: any AutomationEventTransport

  func events(_ request: CloudAutomationRequest) -> AsyncThrowingStream<
    CloudAutomationStreamEvent, Error
  > {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          var urlRequest = URLRequest(
            url: baseURL.appending(path: "v1/me/cloud-ai/automation-draft")
          )
          urlRequest.httpMethod = "POST"
          urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
          urlRequest.setValue(
            "Bearer \(try await tokens.accessToken())",
            forHTTPHeaderField: "Authorization"
          )
          urlRequest.httpBody = try JSONEncoder().encode(request)
          for try await event in transport.events(for: urlRequest) {
            let decoded = try JSONDecoder().decode(
              CloudAutomationStreamEvent.self, from: event.data)
            continuation.yield(decoded)
            switch decoded {
            case .partial: break
            case .final, .error:
              continuation.finish()
              return
            }
          }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}

extension AutomationStreamClient: AutomationEventStreaming {}

/// Reads server-sent events from URLSession byte lines.
nonisolated struct URLSessionAutomationTransport: AutomationEventTransport {
  var session: URLSession = .shared

  func events(for request: URLRequest) -> AsyncThrowingStream<AutomationServerEvent, Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        do {
          let (bytes, response) = try await session.bytes(for: request)
          guard let http = response as? HTTPURLResponse else {
            throw AutomationStreamError.unavailable
          }
          guard http.statusCode == 200 else {
            throw http.statusCode == 401
              ? AutomationStreamError.unauthorized
              : AutomationStreamError.http(http.statusCode)
          }
          var parser = AutomationEventParser()
          var line: [UInt8] = []
          for try await byte in bytes {
            if byte == 0x0A {
              if let event = parser.consume(String(bytes: line, encoding: .utf8) ?? "") {
                continuation.yield(event)
              }
              line.removeAll(keepingCapacity: true)
            } else {
              line.append(byte)
            }
          }
          if !line.isEmpty,
            let event = parser.consume(String(bytes: line, encoding: .utf8) ?? "")
          {
            continuation.yield(event)
          }
          if let event = parser.consume("") { continuation.yield(event) }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
