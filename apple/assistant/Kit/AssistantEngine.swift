import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Who reads the request (shared kit: copy this file as it is)
//
// Apple's on-device model (Foundation Models) when this device has it ready AND it supports the language the person
// wrote in; the rules (AssistantMatcher) otherwise, and again whenever the model gives nothing usable. The model only
// ever fills one tool call whose arguments are an enumeration of this app's allow-list (and of the screens the account
// has): its free text is never shown, never run, never handed to the web view. Whatever it picks is checked again by
// `AssistantMatcher.validate`. No server model, no network: Private Cloud Compute is deliberately not used.
//
// Fact checked on this SDK (iOS / macOS 27.2) and on a Mac with Apple Intelligence on: the on-device model lists 24
// locales and Arabic is not one of them, so Arabic requests always go to the rules. The check runs at every request
// (`supportsLocale`), so the day the model supports Arabic it is used for Arabic too, with no change here.

enum AssistantEngineKind: String { case model, rules }

enum AssistantEngine {
    /// The plan for what the person typed, and which engine made it.
    static func plan(for text: String, matcher: AssistantMatcher) async -> (plan: AssistantPlan?, engine: AssistantEngineKind) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), AssistantModel.canRead(text),
           let raw = await AssistantModel.plan(for: text, matcher: matcher), let checked = matcher.validate(raw) {
            return (checked, .model)
        }
        #endif
        return (matcher.plan(for: text), .rules)
    }

    /// For the README, tests and support: is the on-device model ready here, and does it read this language?
    static func status(language: String) -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                return model.supportsLocale(Locale(identifier: language)) ? "model" : "rules (language \(language) not supported)"
            case .unavailable(let reason):
                return "rules (model unavailable: \(reason))"
            @unknown default:
                return "rules"
            }
        }
        #endif
        return "rules (no on-device model on this system)"
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
enum AssistantModel {
    /// Ready on this device, and supports the language of this text (checked at run time, every time).
    static func canRead(_ text: String) -> Bool {
        let model = SystemLanguageModel.default
        guard case .available = model.availability, let language = AssistantText.language(of: text) else { return false }
        return model.supportsLocale(Locale(identifier: language))
    }

    /// One tool call from the allow-list, or nil (no call, an error, a refusal, or more than six seconds).
    static func plan(for text: String, matcher: AssistantMatcher) async -> AssistantPlan? {
        let box = AssistantChoiceBox()
        guard let tool = try? AssistantChoiceTool(actions: matcher.actions, destinations: matcher.destinations, box: box) else { return nil }
        let menu = matcher.actions.map { "- \($0.id): \($0.summary)" }.joined(separator: "\n")
        let screens = matcher.destinations.map { "- \($0.id): \($0.label)" }.joined(separator: "\n")
        let instructions = """
        You choose one action of a study app for the person's request. Call the tool \(tool.name) exactly once with the \
        action that fits best. Use only these actions:
        \(menu)
        Screens the person can open:
        \(screens)
        If nothing fits, choose help.
        """
        let session = LanguageModelSession(model: .default, tools: [tool], instructions: instructions)
        var options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 160)
        if #available(iOS 27.0, macOS 27.0, *) { options.toolCallingMode = .required }
        let prompt = String(text.prefix(400))
        await withTaskGroup(of: Void.self) { group in
            group.addTask { _ = try? await session.respond(to: prompt, options: options) }
            group.addTask { try? await Task.sleep(nanoseconds: 6_000_000_000) }
            _ = await group.next()
            group.cancelAll()
        }
        return box.value
    }
}

/// The model's only way to act: it records a choice. Arguments are enumerations of the allow-list's ids and of the
/// account's screens, so the model cannot even express anything else.
@available(iOS 26.0, macOS 26.0, *)
final class AssistantChoiceTool: Tool {
    typealias Arguments = GeneratedContent
    typealias Output = String

    let name = "chooseAction"
    let description = "Records the one app action that answers the person's request."
    let parameters: GenerationSchema
    private let box: AssistantChoiceBox

    init(actions: [AssistantAction], destinations: [AssistantDestination], box: AssistantChoiceBox) throws {
        self.box = box
        var properties = [DynamicGenerationSchema.Property(
            name: "action", description: "The id of one listed action.",
            schema: DynamicGenerationSchema(name: "ActionID", anyOf: actions.map(\.id)))]
        if !destinations.isEmpty, actions.contains(where: { $0.params.contains(.screen) }) {
            properties.append(DynamicGenerationSchema.Property(
                name: "screen", description: "Only for an action that opens a screen: the screen's id.",
                schema: DynamicGenerationSchema(name: "ScreenID", anyOf: destinations.map(\.id)), isOptional: true))
        }
        if actions.contains(where: { $0.params.contains(.time) }) {
            properties.append(DynamicGenerationSchema.Property(
                name: "time", description: "Only for a new brief time: 24-hour HH:mm, such as 06:30.",
                schema: DynamicGenerationSchema(type: String.self), isOptional: true))
        }
        parameters = try GenerationSchema(root: DynamicGenerationSchema(name: "Choice", properties: properties), dependencies: [])
    }

    func call(arguments: GeneratedContent) async throws -> String {
        let action = (try? arguments.value(String.self, forProperty: "action")) ?? ""
        let screen = try? arguments.value(String.self, forProperty: "screen")
        let time = (try? arguments.value(String.self, forProperty: "time")).flatMap { AssistantText.time(in: $0) }
        box.keep(AssistantPlan(action: action, screen: screen, hour: time?.hour, minute: time?.minute))
        return "Recorded. The app shows the result on screen."
    }
}

/// The first choice the tool records (a model may call a tool more than once; only the first counts).
final class AssistantChoiceBox: @unchecked Sendable {
    private let lock = NSLock()
    private var plan: AssistantPlan?
    func keep(_ p: AssistantPlan) { lock.lock(); if plan == nil { plan = p }; lock.unlock() }
    var value: AssistantPlan? { lock.lock(); defer { lock.unlock() }; return plan }
}
#endif
