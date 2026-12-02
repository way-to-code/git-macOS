//
//  GitRepository.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

public class GitRepository: Repository {

    // MARK: - Repository
    public weak var delegate: RepositoryDelegate?
    
    private(set) public var localPath: String?
    private(set) public var remoteUrl: URL?
    private(set) public var credentialsProvider: CredentialsProvider
    private var isTemporaryPath = false
    
    /// The last command of git this repository has run; nil until one has run.
    ///
    /// A repository runs one command at a time, so right after a call returns or throws, this is the last command the call
    /// ran: the one that failed, when it throws. Read it there, as the next call on the same repository replaces it.
    public var lastCommand: GitCommand? {
        lastCommandLock.lock()
        defer { lastCommandLock.unlock() }
        
        return _lastCommand
    }
    
    private let lastCommandLock = NSLock()
    private var _lastCommand: GitCommand?
    
    /// Sets up a default path where git executable is located.
    ///
    /// By default /usr/bin/git is used
    ///
    /// - Parameter path: A new path to the git executable application
    public static func installExecutablePath(_ path: String) {
        RepositoryTask.executablePath = path
    }
    
    required public init(fromUrl remoteUrl: URL,
                         using credentials: CredentialsProvider = GitCredentialsProvider.anonymousProvider) {
        self.remoteUrl = remoteUrl
        self.credentialsProvider = credentials
    }
    
    required public init(atPath path: String,
                          using credentials: CredentialsProvider = GitCredentialsProvider.anonymousProvider) throws {
        self.localPath = path
        self.credentialsProvider = credentials
        
        try validateLocalPath()
    }
    
    required internal init(atEmptyPath path: String, using credentials: CredentialsProvider) {
        self.localPath = path
        self.credentialsProvider = credentials
    }
    
    deinit {
        if isTemporaryPath {
            cleanupTemporaryPath()
        }
    }
    
    @discardableResult
    public func stashCreate(options: GitStashOptions = GitStashOptions.default) throws -> RepositoryStashRecord? {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        // before stash is created, get the list of records in order to compare the number of records
        let recordsBefore = try listStashRecords()
        
        let task = StashTask(owner: self, options: options)
        try task.run()
        
        let recordsAfter = try listStashRecords()
        
        guard recordsAfter.records.count > recordsBefore.records.count else {
            /// a new record is not created (probably, nothing to stash)
            return nil
        }
        
        guard let record = recordsAfter.records.first else {
            throw GitError.stashError(message: "Unable to retreive a newly created record from repository")
        }
        
        return record
    }
    
    public func commit(options: GitCommitOptions) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = CommitTask(owner: self, options: options)
        try task.run()
    }

    public func clone(atPath path: String, options: GitCloneOptions = GitCloneOptions.default) throws {
        // check a repository is not cloned yet
        try ensureNotClonedAlready()
        // check for an active operation
        try ensureNoActiveOperations()
        // check a valid path for cloning
        try ensureDirectoryIsEmpty(atPath: path)
        
        guard let remoteUrl = remoteUrl else {
            // fallback, due to no remote path
            throw RepositoryError.repositoryNotInitialized
        }
        
        // add credentials to string using the provider
        let url = try credentialsProvider.urlByAddingCredentials(to: remoteUrl)
        
        // run a task
        let task = CloneTask(toLocalPath: path,
                             fromRemotePath: url.absoluteString,
                             owner: self,
                             options: options)
        try task.run()
        
        // store local cloned path of the repo
        self.localPath = path
    }
    
    public func cloneAtTemporaryPath(options: GitCloneOptions = GitCloneOptions.default) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        let temporaryPath = try FileManager.createTemporaryDirectory()
        isTemporaryPath = true
        
        do {
            try clone(atPath: temporaryPath, options: options)
        } catch {
            // in case the clone fallen, clean up
            cleanupTemporaryPath()
            throw error
        }
    }
    
    private func cleanupTemporaryPath() {
        guard let path = localPath else {
            return
        }
        FileManager.removeDirectory(atPath: path)
    }
    
    public func fetchRemotes(options: GitFetchOptions = GitFetchOptions.default) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = FetchTask(owner: self, options: options)
        try task.run()
    }
    
    public func listStashRecords() throws -> GitStashRecordList {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = StashListTask(owner: self, options: GitStashListOptions())
        try task.run()
        
        return task.records
    }
    
    public func listReferences() throws -> GitReferenceList {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = ReferencesTask(owner: self)
        try task.run()
        
        return GitReferenceList(task.references)
    }
    
    public func checkout(reference: RepositoryReference) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = CheckoutTask(reference: reference, owner: self)
        try task.run()
    }
    
    public func pull(options: GitPullOptions = GitPullOptions.default) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        // # ensure a repository has at least one remote
        guard let remotes = try? listRemotes() else {
            throw RepositoryError.pullFallenRemotesNotFound
        }
        
        guard remotes.remotes.count > 0 else {
            throw RepositoryError.pullFallenRemotesNotFound
        }
        
        // # pull
        let task = PullTask(owner: self, options: options)
        try task.run()
    }
    
    public func push(options: GitPushOptions = GitPushOptions.default) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        let task = PushTask(owner: self, options: options)
        try task.run()
    }
    
    public func stashApply(options: GitStashApplyOptions = .default) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        var resultingOptions = options
        
        if let record = options.stash {
            // a record is provided, validate it exists in the list
            
            guard let foundRecord = stashRecord(from: record) else {
                // fallback as the record has not been found
                throw RepositoryError.unableToApplyStashRecordNotFound(record: record)
            }
            
            // a stash index may be changed after the stash is done, adjust it
            resultingOptions = options.clone(options: options, for: foundRecord)
        }
        
        // apply a stash
        let task = StashApplyTask(owner: self, options: resultingOptions)
        try task.run()
    }
    
    public func stashDrop(record: RepositoryStashRecord?) throws {
        // check for an active operation
        try ensureNoActiveOperations()
        
        // local path must be valid
        try validateLocalPath()
        
        var resultingRecord = record
        
        if let record = record {
            guard let foundRecord = stashRecord(from: record) else {
                // fallback as the record has not been found
                throw RepositoryError.unableToDropStashRecordNotFound(record: record)
            }
            
            resultingRecord = foundRecord
        }
        
        // run the dro task
        let task = StashDropTask(owner: self, options: GitStashDropOptions(stash: resultingRecord))
        try task.run()
        
    }
    
    public func cancel() {
        activeTask?.cancel()
        activeTask = nil
    }
    
    // MARK: - Private
    var activeTask: RepositoryTask?
    
    /// Keeps a command the repository has run, with the password of its credentials provider masked.
    @discardableResult
    func recordCommand(arguments: [String], terminationStatus: Int32, output: String) -> GitCommand {
        let command = GitCommand(arguments: arguments.map { outputByRemovingSensitiveData(from: $0) },
                                 terminationStatus: terminationStatus,
                                 output: outputByRemovingSensitiveData(from: output))
        
        lastCommandLock.lock()
        defer { lastCommandLock.unlock() }
        
        _lastCommand = command
        
        return command
    }
    
    /// Gets every command of git the repository runs, as the command goes: its start, what git writes and its end.
    /// It is for a log of what a call has done.
    ///
    /// It is called while a call of the repository runs, and by the time the call returns it has got everything
    /// of that call. It may be called on another thread than the call, never on two at once: it must not touch
    /// the interface without going to the main thread, and must not call the repository. Set it before the calls
    /// it is for, not while one runs
    public var progressHandler: ((GitCommandProgress) -> Void)?
    
    /// A part of the output of git with the password of the credentials provider masked. Nothing else changes in it
    func outputByMaskingPassword(in output: String) -> String {
        guard let password = credentialsProvider.escapedPassword, !password.isEmpty else {
            return output
        }
        
        return output.replacingOccurrences(of: password, with: String(repeating: "*", count: password.count))
    }
}

// MARK: - Internal (Stash)
extension GitRepository {

    /// Searches an actual stash record in repository by the specified stash record
    fileprivate func stashRecord(from record: RepositoryStashRecord) -> RepositoryStashRecord? {
        // first of all, get stash list
        guard let stashlist = try? listStashRecords() else {
            return nil
        }
        
        // find a record by a hash
        guard let foundRecord = stashlist.records.first(where: { $0.hash == record.hash }) else {
            // fallback as the record has not been found
            return nil
        }
        
        return foundRecord
    }
}

// MARK: - Internal
extension GitRepository {
    
    func ensureNoActiveOperations() throws {
        guard activeTask == nil else {
            throw RepositoryError.activeOperationInProgress
        }
    }
    
    func ensureDirectoryIsEmpty(atPath localPath: String) throws {
        var isDirectory = ObjCBool(true)
        _ = FileManager.default.fileExists(atPath: localPath, isDirectory: &isDirectory)
        
        if isDirectory.boolValue {
            // in case the specified path is directory, check it is empty
            let content = (try? FileManager.default.contentsOfDirectory(atPath: localPath)) ?? []
            
            guard content.count == 0 else {
                throw RepositoryError.cloneErrorDirectoryIsNotEmpty(atPath: localPath)
            }
        }
    }
    
    func ensureNotClonedAlready() throws {
        if localPath != nil {
            throw RepositoryError.repositoryHasBeenAlreadyCloned
        }
    }
    
    func validateLocalPath() throws {
        guard let localPath = localPath else {
            throw RepositoryError.repositoryNotInitialized
        }
        
        let url = URL(fileURLWithPath: localPath)
        
        // #1. Check the local path exists and is valid
        switch FileManager.checkFile(at: url) {
        case .notExists:
            throw RepositoryError.repositoryLocalPathNotExists
            
        case .exists(let isDirectory):
            guard isDirectory else {
                throw RepositoryError.repositoryLocalPathNotExists
            }
        }

        let gitUrl = url.appendingPathComponent(".git")

        // #2. Check whether .git folder exists
        switch FileManager.checkFile(at: gitUrl) {
        case .notExists:
            throw RepositoryError.repositoryInvalidGitDirectory(atPath: gitUrl.relativePath)
            
        case .exists(let isDirectory):
            guard isDirectory else {
                throw RepositoryError.repositoryInvalidGitDirectory(atPath: gitUrl.relativePath)
            }
        }
    }
    
    func outputByRemovingSensitiveData(from output: String) -> String {
        // # remove leading and trailing newlines
        let output = output.trimmingCharacters(in: .newlines)
        
        var replacingWith = ""
        let escapedPassword = credentialsProvider.escapedPassword ?? ""

        for _ in escapedPassword {
            replacingWith += "*"
        }
        
        // # remove passwords
        return output.replacingOccurrences(of: escapedPassword, with: replacingWith)
    }
}
