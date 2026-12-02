//
//  GitRemoteFiles.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// A few files of a branch of a remote repository, to read and to change without the whole repository on the disk.
///
/// The object fetches what a branch consists of, without the content of its files, into a folder of its own.
/// Files are downloaded into the folder when they are asked for, are changed there by any means, and are
/// committed and pushed by their paths. The folder is removed with the object.
///
///     let files = try GitRemoteFiles(url: url)
///     try files.open(branch: "main")
///     try files.download("config/app.plist")
///     // ... the file at files.folder is changed ...
///     try files.commit("config/app.plist", message: "Change the configuration")
///     try files.push()
///
/// It is not a working copy: there is no index, no status of git and no merge, and one object has one branch.
/// A repository that needs them is cloned with `GitRepository`.
///
/// The calls return when git has finished. One call runs at a time: the object is not used from two threads
/// at once.
public final class GitRemoteFiles {
    
    /// The folder the files are downloaded into, each by its path: `config/app.plist` is
    /// `<folder>/config/app.plist`. A new file is put there the same way. It is removed with the object
    public let folder: URL
    
    private let repository: GitRepository
    private var isOpened = false
    
    /// - Parameters:
    ///   - url: The address of the remote repository
    ///   - credentials: The name and the password the server asks for
    ///   - progress: Gets every command of git as it goes, for a log. It is called while a call of the object
    ///     runs, and by the time the call returns it has got everything. It may be called on another thread than
    ///     the call, never on two at once: it must not touch the interface without going to the main thread,
    ///     and must not call the object
    public init(url: URL,
                credentials: CredentialsProvider = GitCredentialsProvider.anonymousProvider,
                progress: ((GitCommandProgress) -> Void)? = nil) throws {
        repository = GitRepository(fromUrl: url, using: credentials)
        repository.progressHandler = progress
        
        folder = URL(fileURLWithPath: try FileManager.createTemporaryDirectory(), isDirectory: true)
    }
    
    deinit {
        FileManager.removeDirectory(atPath: folder.path)
    }
    
    /// Connects to a branch: fetches its last commit and the names of its files, without their content.
    ///
    /// It is the first call, and it is made once: another branch is another object. It asks the server.
    /// - Parameter branch: The name of the branch: `main`
    public func open(branch: String) throws {
        let options = GitCloneOptions()
        options.branches = .single(named: branch)
        options.tags = .noTags
        options.depth = .head
        options.checkout = .noCheckout
        options.filter = .omitAllBlobs
        
        try repository.clone(atPath: folder.path, options: options)
        
        isOpened = true
    }
    
    /// Lists the files the branch has, downloaded or not.
    ///
    /// It asks nothing of the server and writes nothing to the disk.
    /// - Parameter path: A folder, relative to the root of the repository, to list the files of, however deep.
    ///   Without it every file of the branch is listed
    /// - Returns: The files by their paths. A path the branch does not have gives no files
    public func list(_ path: String? = nil) throws -> [GitRemoteFile] {
        let paths = path.map { [$0] } ?? []
        
        try GitRemoteFiles.validate(paths)
        
        return try entries(of: paths).map { file(of: $0) }
    }
    
    /// Brings files of the branch to the disk, into `folder`.
    ///
    /// Every call is one request to the server, however many paths it has, so name everything that is needed
    /// in one call. A file that is on the disk already is not asked again and is not written over, so a file that
    /// is changed keeps its changes.
    /// - Parameter paths: Files and folders, relative to the root of the repository: `config/app.plist`,
    ///   `localizations`. A folder stands for every file in it, however deep
    /// - Returns: The files that are on the disk now, in the order of the paths
    /// - Throws: `GitError.remoteFilesError` when the branch has nothing at a path. No file is written then
    @discardableResult
    public func download(_ paths: String...) throws -> [GitRemoteFile] {
        return try download(paths)
    }
    
    /// Brings files of the branch to the disk, as `download(_:)` with the paths one by one does
    @discardableResult
    public func download(_ paths: [String]) throws -> [GitRemoteFile] {
        try GitRemoteFiles.validate(paths)
        
        let entries = try entries(of: paths)
        var files: [TreeEntry] = []
        var listed = Set<String>()
        
        for path in paths {
            let found = entries.filter { $0.path == path || $0.path.hasPrefix(path + "/") }
            
            guard !found.isEmpty else {
                throw GitRemoteFiles.failure("'\(path)' is not a file or a folder of the branch")
            }
            
            files.append(contentsOf: found.filter { listed.insert($0.path).inserted })
        }
        
        let absent = files.filter { !FileManager.default.fileExists(atPath: url(of: $0.path).path) }
        
        try fetchMissingObjects(absent.map { $0.name })
        
        try write(absent)
        
        return files.map { file(of: $0) }
    }
    
    /// Brings the listed files to the disk, as `download(_:)` with their paths does
    @discardableResult
    public func download(_ files: [GitRemoteFile]) throws -> [GitRemoteFile] {
        return try download(files.map { $0.path })
    }
    
    /// Finds the files of `folder` that are not what the branch has: the ones a commit can take.
    ///
    /// It looks at every file of the folder, the ones nobody has named too. It asks nothing of the server.
    public func changes() throws -> [GitRemoteFileChange] {
        let paths = try localFiles()
        
        guard !paths.isEmpty else {
            return []
        }
        
        let names = try objectNames(of: paths, written: false)
        var entries: [String: TreeEntry] = [:]
        
        for entry in try self.entries(of: paths) {
            entries[entry.path] = entry
        }
        
        return zip(paths, names).compactMap { path, name in
            guard let entry = entries[path] else {
                return GitRemoteFileChange(path: path, kind: .added)
            }
            
            return entry.name == name ? nil : GitRemoteFileChange(path: path, kind: .modified)
        }
    }
    
    /// Makes a commit of the named files, as they are on the disk now, on top of the branch.
    ///
    /// Nothing but the named files gets into the commit: every other file of the branch stays as it is, on the
    /// disk or not. A file the branch does not have is added. A file that is what the branch has is left out.
    /// The commit is not on the server until `push(options:)`. No hook of git runs.
    /// - Parameters:
    ///   - paths: Files of `folder`, relative to the root of the repository: `config/app.plist`
    ///   - message: A message of the commit
    /// - Returns: The commit
    /// - Throws: `GitError.remoteFilesError` when a file is not on the disk, or when no file differs from the branch
    @discardableResult
    public func commit(_ paths: String..., message: String) throws -> GitCommitTreeResult {
        return try commit(paths, message: message)
    }
    
    /// Makes a commit of the named files, as `commit(_:message:)` with the paths one by one does
    @discardableResult
    public func commit(_ paths: [String], message: String) throws -> GitCommitTreeResult {
        try GitRemoteFiles.validate(paths)
        
        var listed = Set<String>()
        let paths = paths.filter { listed.insert($0).inserted }
        
        for path in paths where !GitRemoteFiles.isFile(at: url(of: path)) {
            throw GitRemoteFiles.failure("'\(path)' is not a file of the folder")
        }
        
        var entries: [String: TreeEntry] = [:]
        
        for entry in try self.entries(of: paths) {
            entries[entry.path] = entry
        }
        
        let names = try objectNames(of: paths, written: true)
        let changed = zip(paths, names).filter { path, name in entries[path]?.name != name }
        
        guard !changed.isEmpty else {
            throw GitRemoteFiles.failure("There is nothing to commit: the files are what the branch has")
        }
        
        // The commit is made in an index of its own: the repository has none, as nothing is checked out in it
        let index = FileManager.default.temporaryDirectory.appendingPathComponent("git-macos-\(UUID().uuidString)")
        let environment = ["GIT_INDEX_FILE": index.path]
        
        defer {
            try? FileManager.default.removeItem(at: index)
            try? FileManager.default.removeItem(atPath: index.path + ".lock")
        }
        
        try run("read-tree", ["HEAD"], environment: environment)
        
        for (path, name) in changed {
            let mode = entries[path]?.mode ?? "100644"
            
            try run("update-index", ["--add", "--cacheinfo", "\(mode),\(name),\(path)"], environment: environment)
        }
        
        // Without --missing-ok git fetches every file of the branch, to check it is there
        let treeTask = try run("write-tree", ["--missing-ok"], environment: environment)
        
        guard let tree = treeTask.writtenObjectName() else {
            throw GitRemoteFiles.failure(treeTask.output ?? "Unknown error")
        }
        
        let options = GitCommitTreeOptions(tree: tree, message: message)
        options.parents = ["HEAD"]
        
        let commitTask = CommitTreeTask(owner: repository, options: options)
        try commitTask.run()
        
        let reference = GitUpdateReferenceOptions(name: "HEAD", object: commitTask.result.commit)
        try UpdateRefTask(owner: repository, options: reference).run()
        
        return commitTask.result
    }
    
    /// Makes a commit of the files that are changed, as `commit(_:message:)` with their paths does
    @discardableResult
    public func commit(_ changes: [GitRemoteFileChange], message: String) throws -> GitCommitTreeResult {
        return try commit(changes.map { $0.path }, message: message)
    }
    
    /// Sends the commits of the branch to the remote repository.
    ///
    /// When the branch of the server has other commits by then, the server refuses and the call throws: the changes
    /// are made again in a new object.
    public func push(options: GitRemoteFilesPushOptions = GitRemoteFilesPushOptions()) throws {
        try run("push", ["--progress", "origin", "HEAD"] + options.parameters.map { "--push-option=\($0)" })
    }
    
    /// Stops the call that is running, from another thread. The call throws, and the object can be used again
    public func cancel() {
        repository.cancel()
    }
}

// MARK: - Private
private extension GitRemoteFiles {
    
    /// A file as the tree of the branch has it
    struct TreeEntry {
        let mode: String
        let name: String
        let path: String
    }
    
    static func failure(_ message: String) -> Error {
        return GitError.remoteFilesError(message: message)
    }
    
    /// A path names a file or a folder inside the repository
    static func validate(_ paths: [String]) throws {
        for path in paths {
            let components = path.components(separatedBy: "/")
            
            guard !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." || $0 == ".git" }) else {
                throw failure("'\(path)' is not a path from the root of the repository")
            }
        }
    }
    
    static func isFile(at url: URL) -> Bool {
        var isDirectory = ObjCBool(false)
        
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && !isDirectory.boolValue
    }
    
    func url(of path: String) -> URL {
        return folder.appendingPathComponent(path)
    }
    
    func file(of entry: TreeEntry) -> GitRemoteFile {
        let url = url(of: entry.path)
        
        return GitRemoteFile(path: entry.path, url: url, isDownloaded: GitRemoteFiles.isFile(at: url))
    }
    
    @discardableResult
    func run(_ command: String, _ options: [String], environment: [String: String] = [:]) throws -> RawCommandTask {
        guard isOpened else {
            throw GitRemoteFiles.failure("No branch is opened")
        }
        
        try repository.ensureNoActiveOperations()
        
        let task = RawCommandTask(command: command, owner: repository, options: options, failure: GitRemoteFiles.failure)
        task.environment = environment
        try task.run()
        
        return task
    }
    
    /// The files the branch has at the paths and under them, by their paths. Without paths, every file of the branch
    func entries(of paths: [String]) throws -> [TreeEntry] {
        let task = try run("ls-tree", ["-r", "-z", "HEAD"] + (paths.isEmpty ? [] : ["--"] + paths))
        var entries: [TreeEntry] = []
        
        // An entry is `<mode> <type> <name>`, a tab and the path, and ends with NUL: a path is never quoted then
        for record in (task.standardOutput ?? "").utf8.split(separator: 0) {
            let line = String(decoding: record, as: UTF8.self)
            
            guard let tab = line.firstIndex(of: "\t") else { continue }
            
            let fields = line[..<tab].split(separator: " ")
            
            // What is not a file is a repository inside the repository, and has no content to download
            guard fields.count == 3, fields[1] == "blob" else { continue }
            
            entries.append(TreeEntry(mode: String(fields[0]), name: String(fields[2]), path: String(line[line.index(after: tab)...])))
        }
        
        return entries
    }
    
    /// Fetches the objects the repository does not have, all of them in one request
    func fetchMissingObjects(_ names: [String]) throws {
        guard !names.isEmpty else {
            return
        }
        
        // With --missing=print git names what is missing and does not fetch it one by one
        let listing = try run("rev-list", ["--objects", "--no-walk", "--missing=print"] + Set(names).sorted())
        let missing = (listing.standardOutput ?? "").split(separator: "\n")
            .filter { $0.hasPrefix("?") }
            .map { String($0.dropFirst()) }
        
        guard !missing.isEmpty else {
            return
        }
        
        // An object asked by its name is not a commit to negotiate about, and git refuses it without this setting
        let options = ["origin", "--no-tags", "--no-write-fetch-head", "--recurse-submodules=no", "--filter=blob:none"]
        
        guard isOpened else {
            throw GitRemoteFiles.failure("No branch is opened")
        }
        
        let fetch = RawCommandTask(command: "fetch", owner: repository, options: options + missing, failure: GitRemoteFiles.failure)
        fetch.configuration = ["fetch.negotiationAlgorithm=noop"]
        try fetch.run()
    }
    
    /// Writes files of the branch into the folder, with the content git keeps, byte for byte.
    ///
    /// git gives all of them in one run: a run for a file takes longer than the file itself
    func write(_ entries: [TreeEntry]) throws {
        guard !entries.isEmpty else {
            return
        }
        
        let names = FileManager.default.temporaryDirectory.appendingPathComponent("git-macos-\(UUID().uuidString)")
        let contents = names.appendingPathExtension("contents")
        
        defer {
            try? FileManager.default.removeItem(at: names)
            try? FileManager.default.removeItem(at: contents)
        }
        
        try Data((entries.map { $0.name }.joined(separator: "\n") + "\n").utf8).write(to: names)
        
        let task = RawCommandTask(command: "cat-file", owner: repository, options: ["--batch"], failure: GitRemoteFiles.failure)
        task.standardInputPath = names.path
        task.standardOutputPath = contents.path
        try task.run()
        
        let data = try Data(contentsOf: contents, options: .mappedIfSafe)
        var position = data.startIndex
        var files: [(entry: TreeEntry, content: Data)] = []
        
        // An object is `<name> <type> <size>`, a new line, the content of that size and a new line
        for entry in entries {
            guard let lineEnd = data[position...].firstIndex(of: 0x0A),
                  let size = Int(String(decoding: data[position..<lineEnd], as: UTF8.self).split(separator: " ").last ?? ""),
                  String(decoding: data[position..<lineEnd], as: UTF8.self).hasPrefix(entry.name + " blob "),
                  data.endIndex - lineEnd > size else {
                throw GitRemoteFiles.failure("The content of '\(entry.path)' can not be read")
            }
            
            let start = lineEnd + 1
            
            files.append((entry, data[start..<start + size]))
            position = start + size + 1
        }
        
        for (entry, content) in files {
            let url = url(of: entry.path)
            
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: url)
            
            if entry.mode == "100755" {
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            }
        }
    }
    
    /// The names git gives the content of files of the folder, in the order of the paths. The content is taken as it
    /// is: no filter of the repository changes it
    func objectNames(of paths: [String], written: Bool) throws -> [String] {
        let options = (written ? ["-w"] : []) + ["--no-filters", "--"] + paths.map { url(of: $0).path }
        let task = try run("hash-object", options)
        let names = (task.standardOutput ?? "").split(separator: "\n").map { String($0) }
        
        guard names.count == paths.count else {
            throw GitRemoteFiles.failure(task.output ?? "Unknown error")
        }
        
        return names
    }
    
    /// The files of the folder by their paths, what git keeps for itself left out
    func localFiles() throws -> [String] {
        guard isOpened else {
            throw GitRemoteFiles.failure("No branch is opened")
        }
        
        return try FileManager.default.subpathsOfDirectory(atPath: folder.path)
            .filter { $0 != ".git" && !$0.hasPrefix(".git/") && GitRemoteFiles.isFile(at: url(of: $0)) }
            .sorted()
    }
}
