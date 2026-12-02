//
//  RepositoryTask.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

protocol TaskRequirable: AnyObject {
    
    /// A command name in repository
    var name: String { get }
    
    /// Method must handle an output received from command line
    func handle(output: String)
    
    /// Method must handle an error output received from command line
    func handle(errorOutput: String)
    
    /// Finishes task running and raises an exception if needed
    func finish(terminationStatus: Int32) throws
}

class RepositoryTask {
    
    /// A path to git executable file on the disk
    static var executablePath = "/usr/bin/git"

    // MARK: - Private
    private(set) weak var repository: GitRepository!
    
    /// A git operation working directory
    var workingPath: String?
    
    /// A git operation parameters
    private(set) var parameters = [String]()
    
    /// Settings of git for this operation alone, as `name=value`: they are passed with `-c` before the command
    var configuration = [String]()
    
    /// Variables the operation gets in its environment, besides the ones every operation has
    var environment = [String: String]()
    
    /// A file the standard output is written into as it is. `standardOutput` and `output` do not have it then
    var standardOutputPath: String?
    
    /// A file the operation reads as its standard input
    var standardInputPath: String?
    
    /// A posix process for running a new git operation
    private var process: ProcessSpawn?
    
    /// The final task output received from a git operation: the standard output and the error one, as they came
    private(set) var output: String?
    
    /// The standard output alone. What git answers is read from it: git writes its warnings into the error output
    private(set) var standardOutput: String?
    
    fileprivate weak var __self: TaskRequirable!
    
    /// MARK: - Public
    init(owner: GitRepository, options: ArgumentConvertible) {
         guard self is TaskRequirable else {
            fatalError("Task must conform to \(String(describing: TaskRequirable.self)) protocol, but it doesn't")
        }
        
        repository = owner
        repository.activeTask = self
        
        __self = self as? TaskRequirable
        
        workingPath = repository.localPath
        add(options.toArguments())
    }
    
    func add(_ arguments: [String]) {
        parameters.append(contentsOf: arguments)
    }
    
    final func run() throws {
        // prepare command line arguments
        var commandLine = [RepositoryTask.executablePath]
        
        if let path = workingPath {
            // Run as if git was started in <path>
            commandLine.append("-C")
            commandLine.append(path)
        }
        
        for setting in configuration {
            commandLine.append("-c")
            commandLine.append(setting)
        }
        
        commandLine.append(__self.name)
        commandLine.append(contentsOf: parameters)
        
        // notify about a task 
        repository.delegate?.repository(repository, willStartTaskWithArguments: commandLine)
        
        let arguments = ([__self.name] + parameters).map { repository.outputByMaskingPassword(in: $0) }
        repository.progressHandler?(.willRun(arguments: arguments))
        
        var environmentVariables = [String]()
        
        // Git need to know $HOME environment variable
        if let home = getenv("HOME") {
            environmentVariables.append("HOME=\(String(cString:home))")
        }

        for (name, value) in environment {
            environmentVariables.append("\(name)=\(value)")
        }
        
        process = try ProcessSpawn(args: commandLine, envs: environmentVariables, workingPath: workingPath, output: { [weak self] (output) in
            self?.receive(output, isError: false)
        }, errorOutput: { [weak self] (output) in
            self?.receive(output, isError: true)
        }, outputPath: standardOutputPath, inputPath: standardInputPath)
        
        try process?.run()
        
        guard let process = process else {
            try __self.finish(terminationStatus: -1)
            return
        }

        defer {
            // Clean up
            repository.activeTask = nil
        }
        
        // Before the task finishes: it throws when git fails, and the command must be there to say what failed
        let command = repository.recordCommand(arguments: [__self.name] + parameters,
                                               terminationStatus: process.terminationStatus,
                                               output: output ?? "")
        
        repository.progressHandler?(.didRun(command))
        
        try __self.finish(terminationStatus: process.terminationStatus)
    }
    
    /// The name of the object git has written, for a command that writes one: the one line of the output that is a full
    /// hash, SHA-1 or SHA-256. Nil when there is no such line, or more than one
    final func writtenObjectName() -> String? {
        let names = (standardOutput ?? "").split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                (line.count == 40 || line.count == 64) && line.allSatisfy { $0.isHexDigit && !$0.isUppercase }
            }
        
        return names.count == 1 ? names.first : nil
    }
    
    final func cancel() {
        process?.cancel()
        process = nil
    }
    
    /// Keeps a part of the output of git, the standard or the error one, and passes it on
    private func receive(_ part: String, isError: Bool) {
        RepositoryTask.append(part, to: &output)
        
        if !isError {
            RepositoryTask.append(part, to: &standardOutput)
        }
        
        if let repository, let progressHandler = repository.progressHandler {
            progressHandler(.output(repository.outputByMaskingPassword(in: part)))
        }
        
        DispatchQueue.main.async { [weak self] in
            self?.__self.handle(output: part)
        }
    }
    
    /// Adds to a text in place: an output may be large, and it comes in many parts
    private static func append(_ part: String, to text: inout String?) {
        if text == nil {
            text = part
        } else {
            text?.append(part)
        }
    }
}
