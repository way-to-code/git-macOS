//
//  LogRecordTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

final class LogRecordTest: XCTestCase {
    private var path: String!
    private var repository: GitRepository!

    override func setUpWithError() throws {
        path = try FileManager.createTemporaryDirectory()

        try git("init", "-q")
        repository = try GitRepository(atPath: path)
    }

    override func tearDown() {
        FileManager.removeDirectory(atPath: path)
    }

    func testFieldsOfRecord() throws {
        try commit("first", date: "1700000000 +0100")
        try commit("second\n\nThe body", date: "1700000100 +0000")

        let records = try repository.listLogRecords().records
        XCTAssert(records.count == 2, "Both commits must be listed")

        let second = records[0]
        let first = records[1]

        XCTAssert(second.hash.count == 40 && second.hash.hasPrefix(second.shortHash), "The hashes must be full and abbreviated")
        XCTAssert(second.parentHashes == first.hash && first.parentHashes.isEmpty, "The parent hashes must be read")
        XCTAssert(second.authorName == "Test" && second.authorEmail == "test@example.com", "The author must be read")
        XCTAssert(second.subject == "second" && second.body == "second\n\nThe body\n", "The subject and the raw body must be read")
        XCTAssert(second.commiterDate == Date(timeIntervalSince1970: 1700000100), "The committer date must be read")
        XCTAssert(first.commiterDate == Date(timeIntervalSince1970: 1700000000), "The committer date must not depend on its time zone")
        XCTAssert(second.refNames.contains("HEAD -> ") && first.refNames.isEmpty, "The reference names must be read")
    }

    func testMessageIsReadAsItIs() throws {
        let subject = "\u{3}\u{3}Subject with \"quotes\" and \\ backslash"
        let body = "See https://example.com/a//b\n\tA tab, a form feed \u{C} and a color \u{1B}[31m"
        try commit("\(subject)\n\n\(body)")

        let records = try repository.listLogRecords().records

        XCTAssert(records.count == 1, "A commit with control characters in its message must be listed")
        XCTAssert(records.first?.subject == subject, "The subject must be read as it is")
        XCTAssert(records.first?.body == "\(subject)\n\n\(body)\n", "The body must be read as it is")
    }

    func testRecordsFromOutput() {
        // A subject that starts with a combining mark must not join the NUL before it
        let output = ["hash", "short", "name", "email", "\u{301}subject", "", "body", "1700000000", ""].joined(separator: "\0") + "\0"

        let records = LogTask.records(from: output)

        XCTAssert(records.count == 1, "One record must be read")
        XCTAssert(records.first?.subject == "\u{301}subject", "The subject must keep its combining mark")
        XCTAssert(records.first?.commiterDate == Date(timeIntervalSince1970: 1700000000), "The date must be read")
    }

    func testRecordsFromEmptyOutput() {
        XCTAssert(LogTask.records(from: "").isEmpty, "An empty output must have no records")
    }
}

// MARK: - Repository
private extension LogRecordTest {
    func commit(_ message: String, date: String = "1700000000 +0000") throws {
        try git("commit", "-q", "--allow-empty", "--cleanup=verbatim", "-m", message, environment: ["GIT_COMMITTER_DATE": date])
    }

    func git(_ arguments: String..., environment: [String: String] = [:]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: path)
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }

        try process.run()
        process.waitUntilExit()

        XCTAssert(process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed")
    }
}
