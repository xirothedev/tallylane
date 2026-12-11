# Apple Foundation Models: dynamic instructions and dynamic profiles

**Date:** 2026-12-10
**Scope:** What Apple officially documents for instructions and configuration that change at runtime in the Foundation Models framework (iOS 26 and iOS 27), whether "dynamic profile" is an official Apple term, and the related dynamic APIs: `DynamicInstructions`, `Profile`, `DynamicProfile`, session properties, history transforms, tool-calling modes, `DynamicGenerationSchema`, `GeneratedContent`, model variants, and adapters.
**Method:** Apple's primary documentation was fetched directly from developer.apple.com (DocC JSON) and read; WWDC25 and WWDC26 Foundation Models session transcripts were read from Apple's video pages; the local iOS 27.2 SDK `FoundationModels.swiftinterface` was inspected for API availability. No app was built and no model was run.
**Constraints observed:** documentation and SDK review only; no device test, no model inference, no network transmission of personal data. The only file written is this note.

## Evidence and classification labels

The project's evidence tags are preserved and scoped as in [docs/research/references.md](references.md):

| Tag | Meaning in this note |
| --- | --- |
| `[V-doc]` | Claim read in an Apple DocC page (developer.apple.com) fetched for this note. Documentation evidence, not runtime evidence. |
| `[V-sdk]` | Claim read in the local iOS 27.2 SDK interface (`FoundationModels.swiftinterface`, Xcode iPhoneOS27.2 SDK). |
| `[V-wwdc]` | Claim stated by Apple engineers in a WWDC session transcript. |
| `[S]` | Secondary source (not used here; no blog post is treated as fact). |
| `[I]` | Inference drawn from the cited facts; not directly stated by Apple. |
| `[H]` | Hypothesis or starting-point design idea, to be tested. |
| `[U]` | Unverified, unknown, or not established by the available evidence. |

Where a tag is scoped (`[V-doc]`, `[V-sdk]`, `[V-wwdc]`), the scope only covers that kind of evidence. Device behavior remains `[U-device]` throughout.

## Summary

- **"Dynamic instructions" is an official Apple API in iOS 27:** the `DynamicInstructions` protocol, whose `body` is re-evaluated before every model request and may contain `Instructions`, `Tool` values, nested `DynamicInstructions`, and conditional content based on app state. `[V-doc]` [2] [3]
- **"Dynamic profile" is also an official Apple term in iOS 27:** `LanguageModelSession.DynamicProfile` is a protocol that orchestrates exactly one active `Profile` at a time; a `Profile` binds `DynamicInstructions` to session-level configuration such as the model, temperature, reasoning level, and tool-calling mode. `[V-doc]` [3] [4] [5]
- **Before iOS 27, instructions were static for the life of a session.** `InstructionsBuilder` allowed conditional construction at initialization time, and `PromptBuilder` allowed per-request dynamic prompts, but there was no documented way to re-evaluate instructions between turns. `[V-doc]` [3] [7] [8]
- **The closest pre-iOS-27 "profile-like" concept was the adapter:** `SystemLanguageModel.Adapter` specialized the on-device model. In the iOS 27.2 SDK it is deprecated since iOS 26.4 and obsoleted in iOS 27.0, and its current documentation page no longer resolves. Model specialization in iOS 27 is expressed through `SystemLanguageModel.UseCase` and `SystemLanguageModel.Variant`, while per-session configuration is expressed through profiles. `[V-sdk]` [16] [17] [18] [23]
- **Related dynamic APIs** include session properties (`@SessionProperty`, `SessionPropertyEntry`), lifecycle modifiers, `historyTransform`, `ToolCallingMode` (allowed/disallowed/required), `DynamicGenerationSchema`/`GeneratedContent` for runtime-shaped structured output, and the `LanguageModel` protocol for pluggable on-device or server models. `[V-doc]` [3] [9] [11] [13] [14] [15] [19]

## 1. "Dynamic instructions"

### 1.1 The official type

`DynamicInstructions` is a protocol introduced in iOS 27.0 (also iPadOS, Mac Catalyst, macOS, tvOS, visionOS, and watchOS 27.0):

```swift
protocol DynamicInstructions
```

Its overview says: "Dynamic instructions provide a declarative approach to assembling instructions and tools that a LanguageModelSession uses. The framework evaluates them before every request to the model, so the body can contain conditional logic that's based on current app state." `[V-doc]` [2]

The `body` requirement is:

```swift
@DynamicInstructionsBuilder var body: Self.Body { get }
```

where `Body` is an associated type. `[V-doc]` [2]

### 1.2 What a body can contain

Apple's documentation and the "Composing dynamic sessions" article show that a `DynamicInstructions` body can contain:

- an `Instructions` block (the `Instructions` struct itself conforms to `DynamicInstructions`);
- `Tool` instances;
- nested `DynamicInstructions` values;
- control-flow statements such as `if`, `switch`, and `ForEach` (the builder provides `ConditionalDynamicInstructions`, `DynamicInstructionsForEach`, `DynamicInstructionsGroup`, `TupleDynamicInstructions`, `EmptyDynamicInstructions`, and `AnyDynamicInstructions`). `[V-doc]` [2] [3]

Apple's example:

```swift
struct PresentationInstructions: DynamicInstructions {
    // The data source for conditional instructions.
    var isEditingImage = true

    var body: some DynamicInstructions {
        // The instructions and tools that remain the same across any use of this type.
        Instructions {
            "Help people improve their presentation."
        }
        ListPhotosTool()
        AddPhotoTool()

        // Depending on the state of the app, include additional instructions
        // that provide the model with more task-specific instructions and tools.
        if isEditingImage {
            ImageEditingInstructions()
        }
    }
}
```

`[V-doc]` [2] [3]

Nesting is explicitly supported: "Nest `DynamicInstructions` conformances to keep each concern self-contained." `[V-doc]` [3]

### 1.3 How it is attached to a session

Two initializers accept dynamic instructions, both iOS 27.0:

```swift
convenience init(model: some LanguageModel = SystemLanguageModel.default,
                 dynamicInstructions: sending some DynamicInstructions,
                 history: some Collection<Transcript.Entry> = [])

let session = LanguageModelSession(dynamicInstructions: PresentationInstructions())
```

`[V-doc]` [3] [6]

The article states: "Because the body of dynamic instructions re-evaluates before each call to the model, the model always sees a snapshot of your app's current state." It also notes that `DynamicInstructions` modifies the instructions entry of the transcript. `[V-doc]` [3] [V-wwdc] [27]

### 1.4 Instructions composed from app state

Because the body is ordinary Swift evaluated per request, instructions can interpolate current state (counts, selected item, mode) or delegate to another type that holds app state. The official Origami sample demonstrates this: `BrainstormInstructions` is a `DynamicInstructions` value that stores the app's `orchestrator` and builds its instruction text from it, rather than passing a fixed string to the session. `[V-doc]` [21]

Apple's guidance is to include only what is necessary, because the body evaluates before every request and instructions consume context tokens. `[V-doc]` [2] [3]

### 1.5 "Between turns" updates

Updating instructions between turns is the documented purpose of the API: the body is re-evaluated before every request, so a state change (for example switching from image editing to animation editing) automatically changes the active instruction and tool set on the next request. `[V-doc]` [2] [3]

A related nuance from the KV-cache article: for cache efficiency, Apple recommends a stable prefix and keeping the changing parts late in the instructions. Changing instructions or tools mid-session invalidates cached prefixes. `[V-doc]` [9]

### 1.6 What iOS 26 already offered, and what it did not

- `Instructions` is an iOS 26.0 type. It conforms to `DynamicInstructions`, `InstructionsRepresentable`, `Sendable`, and `Copyable`, and has `init(@InstructionsBuilder _ content: () throws -> Instructions)`. `[V-doc]` [7] [32]
- `InstructionsBuilder` is a result builder (iOS 26.0), so an `Instructions` value can contain `if`/`for` at construction time. `[V-doc]` [7] [32]
- `Prompt` (iOS 26.0) has a `PromptBuilder` that "dynamically controls the prompt's content based on your app's state" per request. `[V-doc]` [8]
- But the session evaluated instructions at initialization: "By default, a language model session evaluates instructions upon initialization, and they remain static for the session." `[V-doc]` [3]

So conditional building existed in iOS 26; per-request re-evaluation of the instructions entry is the iOS 27 addition. `[V-doc]` [3] [7]

## 2. "Dynamic profile"

### 2.1 Is it an official term?

Yes. `LanguageModelSession.DynamicProfile` is an Apple API introduced in iOS 27.0, documented as a protocol, and announced in the June 2026 Foundation Models release notes: "Build multimodal agentic app experiences by using the DynamicProfile API." `[V-doc]` [4] [23]

The documentation defines it as: "A dynamic profile is the top-level coordination layer that manages profiles. It determines which Profile is in an active state and allows a LanguageModelSession to switch between entirely different configurations as app state changes. A body must resolve to a single profile." `[V-doc]` [4]

Apple's WWDC26 session 241 introduces it as "dynamic profiles, our new primitive for building agentic experiences", and session 242 is dedicated to it. `[V-wwdc]` [26] [27]

No use of the term was found in iOS 26-era documentation; the availability metadata says iOS 27.0 and the release notes list it as new in June 2026. `[V-doc]` [4] [23]

### 2.2 The three composable layers

Apple documents three layers:

1. **Dynamic instructions** re-evaluate before every request and supply the instructions and tools needed at that time.
2. **Profiles** associate dynamic instructions with session-level properties, such as which model to use and the reasoning level.
3. **Dynamic profiles** orchestrate transitions between multiple profiles and maintain one active profile at a time.

`[V-doc]` [3]

The `Profile` struct itself conforms to `DynamicProfile`; a `DynamicProfile` body is built with `DynamicProfileBuilder`, which "enforces a hard constraint at compile time so exactly one Profile is active at a time." `[V-doc]` [3] [4] [5]

Apple's example:

```swift
struct PresentationProfile: LanguageModelSession.DynamicProfile {
    var pccModel = PrivateCloudComputeLanguageModel()
    var isEditingImage = true
    var isEditingAnimation = false

    var body: some LanguageModelSession.DynamicProfile {
        if isEditingImage {
            Profile {
                ImageEditingInstructions()
            }
        } else if isEditingAnimation {
            Profile {
                AnimationEditingInstructions()
            }
            .model(pccModel)
            .temperature(0.2)
            .reasoningLevel(.light)
        } else {
            Profile {
                PresentationDynamicInstructions()
            }
            .temperature(0.8)
        }
    }
}

let session = LanguageModelSession(profile: PresentationProfile())
```

`[V-doc]` [3] [6]

### 2.3 Profile modifiers and precedence

The `DynamicProfile` API documents modifiers for:

- model selection: `model(_:)`
- generation: `temperature(_:)`, `samplingMode(_:)`, `reasoningLevel(_:)`, `maximumResponseTokens(_:)`, `toolCallingMode(_:)`
- error policy: `transcriptErrorHandlingPolicy(_:)`
- transcript: `historyTransform(_:)`
- lifecycle: `onActivate`, `onDeactivate`, `onPrompt`, `onResponse`, `onReasoning`, `onDataEntry`, `onToolCall`, `onToolOutput`

`[V-doc]` [4]

When the same value modifier appears at multiple levels, Apple documents a three-tier precedence, highest first:

1. call-site arguments passed to `respond(to:options:)`;
2. the innermost profile modifier;
3. the dynamic profile modifier (as a default for subprofiles).

`[V-doc]` [3]

### 2.4 Lifecycle events and session properties

Unlike value modifiers, lifecycle callbacks accumulate: if a profile and a subprofile both register a callback, both run. Throwing from a callback propagates to the caller's `respond(to:options:)` or `streamResponse(to:options:)`. `[V-doc]` [3]

`@SessionProperty` exposes session state inside `DynamicProfile`, `Profile`, `DynamicInstructions`, and `Tool`:

```swift
@SessionProperty(\.history)
var history

var body: LanguageModelSession.DynamicProfile {
    Profile {
        Instructions("You are a helpful assistant.")
        TodoWriteTool()
    }
    .onResponse {
        if history.count > 100 {
            history = history.suffix(50)
        }
    }
}
```

The built-in `history` property is the transcript excluding instructions segments from `DynamicInstructions`. Custom properties are declared with the `@SessionPropertyEntry` macro on an extension of `SessionPropertyValues`. `[V-doc]` [3] [31]

Apple notes: "Because model output influences the evaluation of DynamicInstructions and Tool, the session history is read-only in these contexts." `[V-doc]` [3]

### 2.5 History transforms and transcript policy

`historyTransform(_:)` is a stateless transform of the transcript sent for one request; it does not change global transcript state:

```swift
Profile {
    Instructions("You help people generate fun and interesting book ideas.")
    MyCustomBookTool()
}
.historyTransform { history in
    Array(history.suffix(20))
}
```

`[V-doc]` [3] [4]

The session transcript itself became mutable in iOS 27 (`transcript` has a `_modify` accessor), and `transcriptErrorHandlingPolicy` is settable with `.revertTranscript` or `.preserveTranscript`. Apple warns that the transcript must not be mutated while `isResponding` is true. `[V-sdk]` [27]

### 2.6 Reusable profile components

`DynamicProfileModifier` packages model selection, temperature, lifecycle callbacks, and similar traits into a reusable modifier:

```swift
struct DebugProfileModifier: LanguageModelSession.DynamicProfileModifier {
    func body(content: Content) -> some LanguageModelSession.DynamicProfile {
        content
            .temperature(0.0)
            .onResponse { response in
                print("Debug response: \(response)")
            }
    }
}
```

`[V-doc]` [3]

## 3. Related dynamic APIs

### 3.1 Session properties

- `LanguageModelSession.properties` (iOS 27.0) returns `SessionPropertyValues`. `[V-doc]` [6]
- `@SessionPropertyEntry` declares a stored property in an extension on `SessionPropertyValues`; `@SessionProperty` reads it in profiles, instructions, and tools. `[V-doc]` [3] [31]
- The transcript is available as the built-in `history` property, and is mutable from profile lifecycle handlers (not from instructions/tools). `[V-doc]` [3]

### 3.2 Dynamic tool sets and tool-calling mode

Tools are part of the dynamic instructions body, so the set of available tools can change with app state; the builder accepts individual `Tool` values, `[any Tool]` arrays, and nested instruction groups. `[V-doc]` [2] [3] [14]

`GenerationOptions.ToolCallingMode` (iOS 27.0) has three modes: `allowed`, `disallowed`, and `required`. Apple's session states that `allowed` is the default, `disallowed` prevents tool calls, and `required` forces the model to call tools until an exit condition changes the mode or a tool throws. `[V-wwdc]` [27] `[V-doc]` [15]

```swift
Profile {
    BreadDatabaseTool()
}
.toolCallingMode(toolCallCount < 1 ? .required : .allowed)
.onToolCall {
    toolCallCount += 1
}
```

`[V-doc]` [15]

### 3.2.1 DynamicGenerationSchema, GenerationSchema, and GeneratedContent

For structured output whose shape is only known at runtime:

- `DynamicGenerationSchema` (iOS 26.0) builds a schema at runtime: properties, arrays, references to other dynamic schemas, `anyOf`, nullability, and guides. `[V-doc]` [11]
- `GenerationSchema` is the validated result of converting dynamic schemas; conversion can throw when references are inconsistent. `[V-doc]` [12]
- `GeneratedContent` holds the generated dynamic values; you read it by property name with `value(_:)`/`value(_:forProperty:)` or `jsonString`. `[V-doc]` [13]

Apple's WWDC25 session 301 describes the flow: create `DynamicGenerationSchema` instances, convert them to a validated `GenerationSchema`, prompt with `respond(to:schema:)`, and read a `GeneratedContent` result. `[V-wwdc]` [25]

The static path is `@Generable` types with `@Guide` annotations; dynamic schemas cover the case where the structure is not known at compile time. `[V-doc]` [12] [13]

### 3.3 Models: LanguageModel, PrivateCloudComputeLanguageModel, SystemLanguageModel

- `LanguageModel` (iOS 27.0) is a protocol for bridging any model into the framework; an executor translates framework types and streams results. `[V-doc]` [19]
- `PrivateCloudComputeLanguageModel` is a `final class` for Apple's server model; a session is created with `LanguageModelSession(model: PrivateCloudComputeLanguageModel())`, subject to PCC eligibility and entitlement. `[V-doc]` [20]
- `SystemLanguageModel` is the on-device model. iOS 27 adds `variant` (`SystemLanguageModel.Variant`: `core3` "AFM 3 Core", `coreAdvanced3` "AFM 3 Core Advanced", plus `displayName`) and keeps `UseCase` (`general`, `contentTagging`). `[V-doc]` [16] [17] [18]

A `Profile` can switch between these models per state, which is the documented mechanism for "local vs server" handoffs. `[V-doc]` [3] [4]

### 3.4 Adapters: the iOS 26 predecessor, now deprecated

In iOS 26, `SystemLanguageModel.Adapter` let an app load a trained adapter (`init(name:)`, `init(fileURL:)`, `compile()`) and create `SystemLanguageModel(adapter:guardrails:)`. Apple's WWDC25 session 286 described "specialized adapters" and the content-tagging adapter as built-in use cases. `[V-sdk]` [24]

Current status in the iOS 27.2 SDK interface:

- `SystemLanguageModel.Adapter` is marked `deprecated: 26.4` and `obsoleted: 27.0`;
- `init(adapter:guardrails:)` is `obsoleted: 27.0`;
- the current DocC URL `/documentation/foundationmodels/systemlanguagemodel/adapter` returns HTTP 404. `[V-sdk]` [1]

This means the adapter API is not a foundation to build on for an iOS 27 app. `[V-sdk]` `[I]`

### 3.5 KV cache and context implications

Apple documents that instructions and tool definitions form a stable prefix. Changing instructions invalidates the cache for tool definitions and the whole transcript; appending to the transcript is cache-friendly. Apple recommends using `init(profile:history:)` to define instructions and tools up front, keeping the changing content late, and calling `prewarm(promptPrefix:)` before the first prompt. `[V-doc]` [9]

The same article warns that transcript rewriting can hurt accuracy, because the model cannot distinguish information that never existed from information that was removed. `[V-doc]` [9]

## 4. Implications for Tallylane [I]

These are inferences from the facts above, not product decisions:

- A `DynamicProfile` could map Tallylane modes (capture, review, forecast, automation drafting) to separate `Profile` values with different instructions/tools and an on-device vs PCC model choice, while keeping one `LanguageModelSession`. `[I]` from [3] [4] [20]
- Stable instructions and tool definitions should stay first and unchanged; mode-specific content should be appended late to preserve the KV cache. `[I]` from [9]
- Untrusted content (pasted receipts, bank messages, merchant text) belongs in prompts, not instructions: Apple explicitly warns that the model is trained to obey instructions over commands received in prompts. `[I]` from [7]
- New code should not adopt `SystemLanguageModel.Adapter`; it is obsoleted in iOS 27. `[I]` from [V-sdk]

## Verification

### Verified against primary sources

| Claim | Evidence |
| --- | --- |
| `DynamicInstructions`, `DynamicProfile`, `Profile`, `DynamicProfileBuilder`, `DynamicInstructionsBuilder`, `@SessionProperty`, `historyTransform`, `ToolCallingMode`, and the profile modifiers exist with the stated availability. | `[V-doc]` [2] [3] [4] [5] [15] and `[V-sdk]` local iOS 27.2 interface |
| Dynamic instruction bodies re-evaluate before every request and may contain instructions, tools, nested dynamic instructions, and conditionals. | `[V-doc]` [2] [3] |
| A dynamic profile body must resolve to exactly one active profile, enforced by the builder. | `[V-doc]` [3] [4] |
| Instructions were static for a session before iOS 27; `InstructionsBuilder` and `PromptBuilder` already existed. | `[V-doc]` [3] [7] [8] |
| Adapters are deprecated in 26.4 and obsoleted in 27.0; current adapter doc URL is 404. | `[V-sdk]` local iOS 27.2 interface; `[V-doc]` [1] |
| `Variant` exposes `core3`, `coreAdvanced3`, and `displayName`; `UseCase` exposes `general` and `contentTagging`. | `[V-doc]` [17] [18]; `[V-sdk]` |
| Dynamic schemas are converted to a validated `GenerationSchema` and produce `GeneratedContent`. | `[V-doc]` [11] [12] [13]; `[V-wwdc]` [25] |
| KV-cache behavior depends on the stability of the instructions/tools prefix. | `[V-doc]` [9]; `[V-wwdc]` [27] |

### Uncertain or unverified

- `[U-device]` Real behavior, latency, and quality of dynamic profiles on an iPhone or iPad: no app was built or run for this note.
- `[U]` Exact per-model KV-cache behavior when profiles switch models or rewrite history; Apple says different models have different caching behavior and measurement is required. [9] [27]
- `[U]` Whether replacing the transcript's `.instructions` entry directly is a supported alternative to `DynamicInstructions`; the transcript is mutable in iOS 27 and contains an `.instructions` case, but Apple documents `DynamicInstructions` as the mechanism. [27] [V-sdk]
- `[U]` Whether the adapter API's absence from current docs is permanent or just a documentation omission; the SDK marks it obsolete, which is the stronger signal. [V-sdk]
- `[U]` Stability of the open-source Foundation Models utilities package APIs (for example `Skills`), which Apple says will be updated between OS releases. [30] [27]
- `[U]` Availability nuance: `DynamicInstructionsGroup` is listed as iOS 27.2, not 27.0. [2]
- `[U]` Vietnamese language support and quality of the on-device model for Tallylane's UI copy; not checked in this note.

## Sources

1. Apple Developer Documentation, Foundation Models framework index. https://developer.apple.com/documentation/foundationmodels
2. Apple Developer Documentation, `DynamicInstructions` (and `DynamicInstructionsGroup`). https://developer.apple.com/documentation/foundationmodels/dynamicinstructions
3. Apple Developer Documentation, "Composing dynamic sessions with instructions and profiles". https://developer.apple.com/documentation/foundationmodels/composing-dynamic-sessions-with-instructions-and-profiles
4. Apple Developer Documentation, `LanguageModelSession.DynamicProfile`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/dynamicprofile
5. Apple Developer Documentation, `LanguageModelSession.Profile`. https://developer.apple.com/documentation/foundationmodels/languagemodelsession/profile
6. Apple Developer Documentation, `LanguageModelSession` (including `init(profile:history:)` and `init(model:dynamicInstructions:history:)`). https://developer.apple.com/documentation/foundationmodels/languagemodelsession
7. Apple Developer Documentation, `Instructions`. https://developer.apple.com/documentation/foundationmodels/instructions
8. Apple Developer Documentation, `Prompt`. https://developer.apple.com/documentation/foundationmodels/prompt
9. Apple Developer Documentation, "Optimizing key-value caching in language model sessions". https://developer.apple.com/documentation/foundationmodels/optimizing-key-value-caching-in-language-model-sessions
10. Apple Developer Documentation, "Managing the context window". https://developer.apple.com/documentation/foundationmodels/managing-the-context-window
11. Apple Developer Documentation, `DynamicGenerationSchema`. https://developer.apple.com/documentation/foundationmodels/dynamicgenerationschema
12. Apple Developer Documentation, `GenerationSchema`. https://developer.apple.com/documentation/foundationmodels/generationschema
13. Apple Developer Documentation, `GeneratedContent`. https://developer.apple.com/documentation/foundationmodels/generatedcontent
14. Apple Developer Documentation, `Tool`. https://developer.apple.com/documentation/foundationmodels/tool
15. Apple Developer Documentation, `GenerationOptions.ToolCallingMode`. https://developer.apple.com/documentation/foundationmodels/generationoptions/toolcallingmode-swift.struct
16. Apple Developer Documentation, `SystemLanguageModel`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel
17. Apple Developer Documentation, `SystemLanguageModel.Variant`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/variant-swift.struct
18. Apple Developer Documentation, `SystemLanguageModel.UseCase`. https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/usecase
19. Apple Developer Documentation, `LanguageModel`. https://developer.apple.com/documentation/foundationmodels/languagemodel
20. Apple Developer Documentation, `PrivateCloudComputeLanguageModel`. https://developer.apple.com/documentation/foundationmodels/privatecloudcomputelanguagemodel
21. Apple Developer Documentation, "Origami: Crafting a dynamic tutorial for Apple Intelligence". https://developer.apple.com/documentation/foundationmodels/origami-crafting-a-dynamic-tutorial-for-apple-intelligence
22. Apple Developer Documentation, "Generate dynamic game content with guided generation and tools". https://developer.apple.com/documentation/foundationmodels/generate-dynamic-game-content-with-guided-generation-and-tools
23. Apple Developer Documentation, "Foundation Models updates". https://developer.apple.com/documentation/updates/foundationmodels
24. Apple, WWDC25 session 286, "Meet the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2025/286/
25. Apple, WWDC25 session 301, "Deep dive into the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2025/301/
26. Apple, WWDC26 session 241, "What's new in the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2026/241/
27. Apple, WWDC26 session 242, "Build agentic app experiences with the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2026/242/
28. Apple, WWDC26 session 319, "Build with the new Apple Foundation Model on Private Cloud Compute". https://developer.apple.com/videos/play/wwdc2026/319/
29. Apple, WWDC26 session 339, "Bring an LLM provider to the Foundation Models framework". https://developer.apple.com/videos/play/wwdc2026/339/
30. Apple, `foundation-models-utilities` (open-source Swift package). https://github.com/apple/foundation-models-utilities
31. Apple Developer Documentation, `SessionPropertyValues`. https://developer.apple.com/documentation/foundationmodels/sessionpropertyvalues
32. Apple Developer Documentation, `InstructionsBuilder`. https://developer.apple.com/documentation/foundationmodels/instructionsbuilder
33. Local SDK evidence: `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk/System/Library/Frameworks/FoundationModels.framework/Modules/FoundationModels.swiftmodule/arm64e-apple-ios.swiftinterface` (inspected 2026-12-10).