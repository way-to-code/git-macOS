//
//  RemoteFilesTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class RemoteFilesTest: XCTestCase {
    
    /// A folder with a repository that plays the server. Its branch has `bytes.dat`, a file that is not a text,
    /// `d/a.txt`, `d/sub/c.txt` and the executable `d/tool.sh`
    private var root: String!
    private var branch: String!
    
    private let bytes = Data([0xFF, 0x00, 0xFE, 0x0A, 0xC3])
    
    /// What the progress handler of the object under test has got
    private var events: [GitCommandProgress] = []
    
    override func setUpWithError() throws {
        root = try FileManager.createTemporaryDirectory()
        events = []
        
        try FileManager.default.createDirectory(atPath: "\(root!)/source", withIntermediateDirectories: true)
        try git(in: "source", "init", "-q")
        try write("a", to: "source/d/a.txt")
        try write("c", to: "source/d/sub/c.txt")
        try write("tool", to: "source/d/tool.sh")
        try bytes.write(to: URL(fileURLWithPath: "\(root!)/source/bytes.dat"))
        try git(in: "source", "add", ".")
        try git(in: "source", "update-index", "--chmod=+x", "d/tool.sh")
        try git(in: "source", "commit", "-q", "-m", "initial")
        branch = try git(in: "source", "symbolic-ref", "--short", "HEAD")
        
        try git(in: "", "clone", "-q", "--bare", "source", "server.git")
        try git(in: "server.git", "config", "uploadpack.allowFilter", "true")
        try git(in: "server.git", "config", "uploadpack.allowAnySHA1InWant", "true")
        try git(in: "server.git", "config", "receive.advertisePushOptions", "true")
    }
    
    override func tearDown() {
        FileManager.removeDirectory(atPath: root)
    }
    
    // MARK: - List
    func testListShowsEveryFileOfBranch() throws {
        let files = try openFiles()
        
        XCTAssert(try files.list().map { $0.path } == ["bytes.dat", "d/a.txt", "d/sub/c.txt", "d/tool.sh"],
                  "Every file of the branch must be listed")
    }
    
    func testListOfFolderShowsItsFilesHoweverDeep() throws {
        let files = try openFiles()
        
        XCTAssert(try files.list("d").map { $0.path } == ["d/a.txt", "d/sub/c.txt", "d/tool.sh"],
                  "The files of the folder and of its folders must be listed")
    }
    
    func testListOfPathBranchDoesNotHaveIsEmpty() throws {
        let files = try openFiles()
        
        XCTAssert(try files.list("none").isEmpty, "A path the branch does not have must give no files, not an error")
    }
    
    func testListDownloadsNothing() throws {
        let files = try openFiles()
        
        _ = try files.list()
        
        XCTAssert(try missingFiles(of: files) == 4, "No file must be fetched to list the files")
    }
    
    func testListTellsDownloadedFiles() throws {
        let files = try openFiles()
        try files.download("d/a.txt")
        
        XCTAssert(try files.list().filter { $0.isDownloaded }.map { $0.path } == ["d/a.txt"],
                  "Only the file that is on the disk must be told as downloaded")
    }
    
    // MARK: - Download
    func testDownloadWritesFileByItsPath() throws {
        let files = try openFiles()
        
        try files.download("d/a.txt")
        
        XCTAssert(try read("d/a.txt", of: files) == "a", "The file must be in the folder, by its path")
    }
    
    func testDownloadOfFolderBringsItsFilesHoweverDeep() throws {
        let files = try openFiles()
        
        let downloaded = try files.download("d")
        
        XCTAssert(downloaded.map { $0.path } == ["d/a.txt", "d/sub/c.txt", "d/tool.sh"],
                  "Every file of the folder must be downloaded")
    }
    
    func testDownloadReturnsFilesInOrderOfPaths() throws {
        let files = try openFiles()
        
        let downloaded = try files.download("d/tool.sh", "bytes.dat", "d")
        
        XCTAssert(downloaded.map { $0.path } == ["d/tool.sh", "bytes.dat", "d/a.txt", "d/sub/c.txt"],
                  "A file must come once, where its path is named first")
    }
    
    func testDownloadReturnsFilesAsDownloaded() throws {
        let files = try openFiles()
        
        XCTAssert(try files.download("d").allSatisfy { $0.isDownloaded }, "The returned files must be on the disk")
    }
    
    func testDownloadKeepsBytes() throws {
        let files = try openFiles()
        
        let file = try XCTUnwrap(try files.download("bytes.dat").first)
        
        XCTAssert(try Data(contentsOf: file.url) == bytes, "A file that is not a text must be written byte for byte")
    }
    
    func testDownloadKeepsExecutable() throws {
        let files = try openFiles()
        
        let file = try XCTUnwrap(try files.download("d/tool.sh").first)
        
        XCTAssert(FileManager.default.isExecutableFile(atPath: file.url.path), "An executable must stay one on the disk")
    }
    
    func testDownloadFetchesOnlyNamedFiles() throws {
        let files = try openFiles()
        
        try files.download("d/a.txt")
        
        XCTAssert(try missingFiles(of: files) == 3, "The files that are not named must not be fetched")
    }
    
    func testDownloadAsksServerOnce() throws {
        let files = try openFiles()
        
        try files.download("d/a.txt", "bytes.dat", "d/sub")
        
        XCTAssert(commands(named: "fetch").count == 1, "Every file of a call must come in one request")
    }
    
    func testDownloadWritesFilesInOneRunOfGit() throws {
        let files = try openFiles()
        
        try files.download("d", "bytes.dat")
        
        XCTAssert(commands(named: "cat-file").count == 1, "git must not be run for every file")
    }
    
    func testDownloadKeepsChangesOfFile() throws {
        let files = try openFiles()
        try files.download("d/a.txt")
        try write("a changed", to: "d/a.txt", of: files)
        
        try files.download("d/a.txt")
        
        XCTAssert(try read("d/a.txt", of: files) == "a changed", "A file that is on the disk must not be written over")
    }
    
    func testDownloadDoesNotAskServerForFileOnDisk() throws {
        let files = try openFiles()
        try files.download("d/a.txt")
        events = []
        
        try files.download("d/a.txt")
        
        XCTAssert(commands(named: "fetch").isEmpty, "A file that is on the disk must not be asked again")
    }
    
    func testDownloadOfListedFiles() throws {
        let files = try openFiles()
        
        try files.download(try files.list("d/sub"))
        
        XCTAssert(try read("d/sub/c.txt", of: files) == "c", "The listed files must be downloaded")
    }
    
    func testDownloadFailsOnPathBranchDoesNotHave() throws {
        let files = try openFiles()
        
        XCTAssertThrowsError(try files.download("none.txt"), "A path the branch does not have must not be passed in silence")
    }
    
    func testDownloadWritesNothingWhenPathIsWrong() throws {
        let files = try openFiles()
        
        _ = try? files.download("d/a.txt", "none.txt")
        
        XCTAssert(try files.list().allSatisfy { !$0.isDownloaded }, "No file must be written when a path is wrong")
    }
    
    func testDownloadFailsOnPathOutsideRepository() throws {
        let files = try openFiles()
        
        XCTAssertThrowsError(try files.download("../outside.txt"), "A path must stay inside the repository")
    }
    
    func testDownloadFailsBeforeBranchIsOpened() throws {
        let files = try GitRemoteFiles(url: serverURL)
        
        XCTAssertThrowsError(try files.download("d/a.txt"), "Nothing can be downloaded before a branch is opened")
    }
    
    // MARK: - Changes
    func testChangesAreNoneAfterDownload() throws {
        let files = try openFiles()
        try files.download("d")
        
        XCTAssert(try files.changes().isEmpty, "Files as the branch has them are not changes")
    }
    
    func testChangesTellModifiedFile() throws {
        let files = try openFiles()
        try files.download("d")
        try write("a changed", to: "d/a.txt", of: files)
        
        XCTAssert(try files.changes().map { "\($0.kind) \($0.path)" } == ["modified d/a.txt"],
                  "The file with another content must be told as modified")
    }
    
    func testChangesTellAddedFile() throws {
        let files = try openFiles()
        try write("new", to: "d/new.txt", of: files)
        
        XCTAssert(try files.changes().map { "\($0.kind) \($0.path)" } == ["added d/new.txt"],
                  "The file the branch does not have must be told as added")
    }
    
    func testChangesAreNoneAfterCommit() throws {
        let files = try openFiles()
        try write("new", to: "d/new.txt", of: files)
        try files.commit("d/new.txt", message: "new")
        
        XCTAssert(try files.changes().isEmpty, "A committed file is what the branch has")
    }
    
    // MARK: - Commit
    func testCommitStoresContentOfFile() throws {
        let files = try changedFiles()
        
        try files.commit("d/a.txt", message: "changed")
        
        XCTAssert(try git(in: files.folder, "show", "HEAD:d/a.txt") == "a changed", "The commit must have the content of the disk")
    }
    
    func testCommitTakesOnlyNamedFile() throws {
        let files = try changedFiles()
        try write("tool changed", to: "d/tool.sh", of: files)
        
        try files.commit("d/a.txt", message: "changed")
        
        XCTAssert(try git(in: files.folder, "diff", "--name-only", "HEAD~1", "HEAD") == "d/a.txt",
                  "A changed file that is not named must stay out of the commit")
    }
    
    func testCommitKeepsEveryOtherFileOfBranch() throws {
        let files = try changedFiles()
        
        try files.commit("d/a.txt", message: "changed")
        
        XCTAssert(try files.list().map { $0.path } == ["bytes.dat", "d/a.txt", "d/sub/c.txt", "d/tool.sh"],
                  "The files that are not on the disk must stay in the branch")
    }
    
    func testCommitKeepsModeOfFile() throws {
        let files = try openFiles()
        try files.download("d/tool.sh")
        try write("tool changed", to: "d/tool.sh", of: files)
        
        try files.commit("d/tool.sh", message: "changed")
        
        XCTAssert(try git(in: files.folder, "ls-tree", "HEAD", "d/tool.sh").hasPrefix("100755"), "An executable must stay one")
    }
    
    func testCommitAddsFileBranchDoesNotHave() throws {
        let files = try openFiles()
        try write("new", to: "new/n.txt", of: files)
        
        try files.commit("new/n.txt", message: "new")
        
        XCTAssert(try git(in: files.folder, "show", "HEAD:new/n.txt") == "new", "The file must be added to the branch")
    }
    
    func testCommitOfChanges() throws {
        let files = try changedFiles()
        try write("new", to: "d/new.txt", of: files)
        
        try files.commit(try files.changes(), message: "changed")
        
        XCTAssert(try git(in: files.folder, "diff", "--name-only", "HEAD~1", "HEAD") == "d/a.txt\nd/new.txt",
                  "Every change must be in the commit")
    }
    
    func testCommitReturnsCommitOfBranch() throws {
        let files = try changedFiles()
        
        let commit = try files.commit("d/a.txt", message: "changed").commit
        
        XCTAssert(try git(in: files.folder, "rev-parse", "HEAD") == commit, "The branch must be moved to the commit")
    }
    
    func testCommitFetchesNoFiles() throws {
        let files = try changedFiles()
        
        try files.commit("d/a.txt", message: "changed")
        
        XCTAssert(try missingFiles(of: files) == 3, "The files the commit does not change must not be fetched")
    }
    
    func testCommitFailsWhenFilesAreWhatBranchHas() throws {
        let files = try openFiles()
        try files.download("d/a.txt")
        
        XCTAssertThrowsError(try files.commit("d/a.txt", message: "nothing"), "A commit without a change must not be made")
    }
    
    func testCommitFailsOnFileThatIsNotOnDisk() throws {
        let files = try openFiles()
        
        XCTAssertThrowsError(try files.commit("d/a.txt", message: "nothing"), "A file that is not downloaded can not be committed")
    }
    
    // MARK: - Push
    func testPushSendsCommit() throws {
        let files = try changedFiles()
        try files.commit("d/a.txt", message: "changed")
        
        try files.push()
        
        XCTAssert(try git(in: "server.git", "show", "HEAD:d/a.txt") == "a changed", "The server must have the commit")
    }
    
    func testPushKeepsEveryFileOfBranchOnServer() throws {
        let files = try changedFiles()
        try files.commit("d/a.txt", message: "changed")
        
        try files.push()
        
        XCTAssert(try git(in: "server.git", "ls-tree", "-r", "--name-only", "HEAD") == "bytes.dat\nd/a.txt\nd/sub/c.txt\nd/tool.sh",
                  "The pushed commit must have every file of the branch")
    }
    
    func testPushPassesParametersToServer() throws {
        let files = try changedFiles()
        try files.commit("d/a.txt", message: "changed")
        
        let options = GitRemoteFilesPushOptions()
        options.parameters = ["a-word-for-the-server"]
        try files.push(options: options)
        
        XCTAssert(commands(named: "push").first?.contains("--push-option=a-word-for-the-server") == true,
                  "The parameters must be passed as push options")
    }
    
    func testPushFailsWhenBranchOfServerHasMoved() throws {
        let files = try changedFiles()
        try files.commit("d/a.txt", message: "changed")
        try write("c of another", to: "source/d/sub/c.txt")
        try git(in: "source", "commit", "-q", "-am", "another")
        try git(in: "source", "push", "-q", "../server.git", "HEAD")
        
        XCTAssertThrowsError(try files.push(), "Commits of the server must not be written over")
    }
    
    // MARK: - Progress
    func testProgressTellsEveryCommandFromStartToEnd() throws {
        let files = try openFiles()
        
        try files.download("d")
        
        XCTAssert(order(of: events).allSatisfy { $0 == "willRun didRun" || $0 == "willRun output didRun" },
                  "A command must start, write and end, in this order: \(order(of: events))")
    }
    
    func testProgressIsCompleteWhenCallReturns() throws {
        let files = try openFiles()
        
        try files.download("d/a.txt")
        
        XCTAssert(commands(named: "cat-file").count == 1 && order(of: events).last?.hasSuffix("didRun") == true,
                  "The last command of the call must be told as ended by the time the call returns")
    }
    
    // MARK: - Folder
    func testFolderIsRemovedWithObject() throws {
        var files: GitRemoteFiles? = try openFiles()
        let folder = try XCTUnwrap(files?.folder.path)
        files = nil
        
        XCTAssert(!FileManager.default.fileExists(atPath: folder), "The folder must not outlive the object")
    }
}

// MARK: - Repository
private extension RemoteFilesTest {
    
    var serverURL: URL {
        return URL(fileURLWithPath: "\(root!)/server.git")
    }
    
    /// The files of the branch of the server, none of them downloaded
    func openFiles() throws -> GitRemoteFiles {
        let files = try GitRemoteFiles(url: serverURL) { [weak self] event in
            self?.events.append(event)
        }
        
        try files.open(branch: branch)
        
        return files
    }
    
    /// The files with `d/a.txt` downloaded and changed
    func changedFiles() throws -> GitRemoteFiles {
        let files = try openFiles()
        
        try files.download("d/a.txt")
        try write("a changed", to: "d/a.txt", of: files)
        
        return files
    }
    
    /// The arguments of the commands with the name that were run
    func commands(named name: String) -> [[String]] {
        return events.compactMap { event in
            guard case .willRun(let arguments) = event, arguments.first == name else {
                return nil
            }
            
            return arguments
        }
    }
    
    /// The events of every command, as `willRun output didRun`. Several parts of an output are told as one
    func order(of events: [GitCommandProgress]) -> [String] {
        var commands: [[String]] = []
        
        for event in events {
            switch event {
            case .willRun:
                commands.append(["willRun"])
            
            case .output:
                if commands.last?.last != "output" {
                    commands[commands.count - 1].append("output")
                }
            
            case .didRun:
                commands[commands.count - 1].append("didRun")
            }
        }
        
        return commands.map { $0.joined(separator: " ") }
    }
    
    /// How many files of the branch the object has not fetched
    func missingFiles(of files: GitRemoteFiles) throws -> Int {
        let objects = try git(in: files.folder, "rev-list", "--objects", "--no-walk", "--missing=print", "HEAD^{tree}")
        
        return objects.split(separator: "\n").filter { $0.hasPrefix("?") }.count
    }
    
    func write(_ text: String, to path: String, of files: GitRemoteFiles) throws {
        let url = files.folder.appendingPathComponent(path)
        
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
    
    func read(_ path: String, of files: GitRemoteFiles) throws -> String {
        return try String(contentsOf: files.folder.appendingPathComponent(path), encoding: .utf8)
    }
    
    func write(_ text: String, to path: String) throws {
        let url = URL(fileURLWithPath: "\(root!)/\(path)")
        
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
    
    @discardableResult
    func git(in folder: String, _ arguments: String...) throws -> String {
        return try git(in: URL(fileURLWithPath: "\(root!)/\(folder)"), arguments)
    }
    
    @discardableResult
    func git(in folder: URL, _ arguments: String...) throws -> String {
        return try git(in: folder, arguments)
    }
    
    /// Runs git in a folder and returns what it wrote, trimmed
    func git(in folder: URL, _ arguments: [String]) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = folder
        process.standardOutput = pipe
        process.standardError = Pipe()
        
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        
        XCTAssert(process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
        
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
