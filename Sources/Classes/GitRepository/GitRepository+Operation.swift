//
//  GitRepository+Operation.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

public extension GitRepository {
    
    /// Finds the operation of git that stopped in the repository and waits to be continued or aborted.
    ///
    /// One operation is reported, the outer one: a rebase or patches from a mailbox first, then a merge, a cherry pick,
    /// a revert, and a squash merge last. A merge or a cherry pick stopped inside a rebase is reported as the rebase,
    /// as `git status` names it. An operation started by another git client is found too. A cherry pick without
    /// a commit (`--no-commit`) leaves git no state and is not reported. References kept in files and in reftable are
    /// both supported.
    ///
    /// git keeps no state of a squash merge but the message of its commit, and `git status` does not tell it. It is
    /// reported while the message is there, even after the changes of the merge are taken back by hand.
    func operationStatus() throws -> GitOperationStatus {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        let paths = try gitPaths(of: GitRepository.operationFiles)
        
        func exists(_ name: String) -> Bool {
            guard let path = paths[name] else {
                return false
            }
            
            return FileManager.default.fileExists(atPath: path)
        }
        
        if exists("rebase-apply") {
            return GitOperationStatus(operation: exists("rebase-apply/applying") ? .applyMailbox : .rebase)
        }
        
        if exists("rebase-merge") {
            return GitOperationStatus(operation: .rebase)
        }
        
        if try referenceExists("MERGE_HEAD") {
            return GitOperationStatus(operation: .merge)
        }
        
        if try referenceExists("CHERRY_PICK_HEAD") {
            return GitOperationStatus(operation: .cherryPick)
        }
        
        if try referenceExists("REVERT_HEAD") {
            return GitOperationStatus(operation: .revert)
        }
        
        if let path = paths["sequencer/todo"], let operation = GitRepository.sequencerOperation(atPath: path) {
            return GitOperationStatus(operation: operation)
        }
        
        if exists("SQUASH_MSG") {
            return GitOperationStatus(operation: .squashMerge)
        }
        
        return GitOperationStatus(operation: nil)
    }
    
    /// Aborts an operation in progress and brings the repository back to where the operation started, as
    /// `git <command> --abort` does.
    ///
    /// A squash merge has no abort of its own and is taken back with `git reset --merge`. It resets the index, so
    /// the staged changes are lost with the ones of the merge. It runs only while the squash merge is the operation
    /// in progress.
    func abortOperation(_ operation: GitOperationType) throws {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        switch operation {
        case .merge:
            try AbortTask(command: "merge", owner: self).run()
            
        case .squashMerge:
            guard try operationStatus().operation == .squashMerge else {
                throw GitError.operationAbortError(message: "There is no squash merge to abort")
            }
            
            let options = GitResetOptions()
            options.mode = .merge
            
            try ResetTask(owner: self, options: options).run()
            
        case .cherryPick:
            try AbortTask(command: "cherry-pick", owner: self).run()
            
        case .revert:
            try AbortTask(command: "revert", owner: self).run()
            
        case .rebase:
            try AbortTask(command: "rebase", owner: self).run()
            
        case .applyMailbox:
            try AbortTask(command: "am", owner: self).run()
        }
    }
}

// MARK: - Internal
extension GitRepository {
    
    /// Whether a reference exists, whatever backend keeps it
    func referenceExists(_ name: String) throws -> Bool {
        let task = VerifyReferenceTask(owner: self, options: ["--quiet", "--verify", name])
        try task.run()
        
        return task.exists
    }
}

// MARK: - Private
private extension GitRepository {
    
    /// The files of the git directory that tell an operation in progress
    static let operationFiles = ["rebase-apply", "rebase-apply/applying", "rebase-merge", "sequencer/todo", "SQUASH_MSG"]
    
    /// The paths of files of the git directory, by their names
    func gitPaths(of names: [String]) throws -> [String: String] {
        guard let localPath else {
            return [:]
        }
        
        let task = RevParseTask(owner: self, options: names.flatMap { ["--git-path", $0] })
        try task.run()
        
        // A path is relative to the working directory of git, or absolute
        let directory = URL(fileURLWithPath: localPath, isDirectory: true)
        var paths: [String: String] = [:]
        
        // A path is found by the name it ends with: the order of the lines is not relied on
        for name in names {
            let matches = task.lines.filter { $0.hasSuffix("/" + name) }
            
            guard matches.count == 1, let line = matches.first else {
                throw GitError.revParseError(message: task.output ?? "Unknown error")
            }
            
            paths[name] = URL(fileURLWithPath: line, relativeTo: directory).standardizedFileURL.path
        }
        
        return paths
    }
    
    /// The operation of a sequence of picks or reverts stopped between two of them, from its first command
    static func sequencerOperation(atPath path: String) -> GitOperationType? {
        guard let todo = try? String(contentsOfFile: path, encoding: .utf8) else {
            return nil
        }
        
        let line = todo.split(separator: "\n").first { !$0.isEmpty && !$0.hasPrefix("#") }
        
        switch line?.split(whereSeparator: { $0 == " " || $0 == "\t" }).first {
        case "pick"?, "p"?:
            return .cherryPick
            
        case "revert"?:
            return .revert
            
        default:
            return nil
        }
    }
}
