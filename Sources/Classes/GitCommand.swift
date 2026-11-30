//
//  GitCommand.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A command of git a repository has run: its arguments, how it ended and what git wrote.
///
/// The arguments and the output have the password of the credentials provider of the repository masked.
public struct GitCommand: Sendable {

    /// The arguments after `git`, the command first: `["fetch", "--all", "--tags"]`.
    public let arguments: [String]

    /// The exit status of git; a process stopped by a signal has the number of the signal.
    public let terminationStatus: Int32

    /// What git wrote, its errors included.
    public let output: String

    public init(arguments: [String], terminationStatus: Int32, output: String) {
        self.arguments = arguments
        self.terminationStatus = terminationStatus
        self.output = output
    }

    /// The command as it is typed in Terminal: `git fetch --all --tags`. An argument with a space or a character the shell
    /// treats in its own way is put in single quotes.
    public var commandLine: String {
        return (["git"] + arguments.map { GitCommand.quoted($0) }).joined(separator: " ")
    }
}

// MARK: - Private
private extension GitCommand {

    static let plainCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_./:=@%+,^~"))

    static func quoted(_ argument: String) -> String {
        guard argument.isEmpty || argument.unicodeScalars.contains(where: { !plainCharacters.contains($0) }) else {
            return argument
        }

        return "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
