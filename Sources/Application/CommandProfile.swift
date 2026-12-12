package struct CommandProfile: Sendable {
    package let verb: String
    package let fixedOptions: [String]
    package let allowedOptions: [String]

    package init(verb: String, fixedOptions: [String], allowedOptions: [String]) {
        self.verb = verb
        self.fixedOptions = fixedOptions
        self.allowedOptions = allowedOptions
    }
}
