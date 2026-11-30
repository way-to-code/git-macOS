//
//  StatusTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import XCTest
import Git

class StatusTest: XCTestCase, RepositoryTest {
    
    var repositoryBundleName: String { "" }

    func testStatusesParsing() {
        // General test case for all available statuses
        let input: [String : [GitFileStatus.ModificationState]] = [
            "M " : [.modified, .unmodified],
            " M" : [.unmodified, .modified],
            "A " : [.added, .unmodified],
            " A" : [.unmodified, .added],
            "D " : [.deleted, .unmodified],
            " D" : [.unmodified, .deleted],
            "C " : [.copied, .unmodified],
            " C" : [.unmodified, .copied],
            "R " : [.renamed, .unmodified],
            " R" : [.unmodified, .renamed],
            "U " : [.unmerged, .unmodified],
            " U" : [.unmodified, .unmerged],
            "! " : [.ignored, .unmodified],
            " !" : [.unmodified, .ignored],
            "? " : [.untracked, .unmodified],
            " ?" : [.unmodified, .untracked]
        ]
        
        for (key, statuses) in input {
            let fileStatus = GitFileStatus(path: "", state: key)
            
            XCTAssert(fileStatus.state.index == statuses[0], "File status state parsing failed for key: \(key)")
            XCTAssert(fileStatus.state.worktree == statuses[1], "File status state parsing failed for key: \(key)")
        }
        
        // Test case for all available conflicts
        let conflicts: [String : GitFileStatus.ConflictState] = [
            "DD" : .unmergedDeletedBoth,
            "AU" : .unmergedAddedByUs,
            "UD" : .unmergedDeletedByThem,
            "UA" : .unmergedAddedByThem,
            "DU" : .unmergedDeletedByUs,
            "AA" : .unmergedAddedBoth,
            "UU" : .unmergedModifiedBoth
        ]
        
        for (key, status) in conflicts {
            let fileStatus = GitFileStatus(path: "", state: key)
            
            XCTAssert(fileStatus.hasConflicts, "File conflict state parsing failed. Expected to have conflict for key: \(key)")
            XCTAssert(fileStatus.state.conflict == status, "File conflict state parsing failed. Expected to have conflict for key: \(key)")
        }
        
        // Test cases for wrong input
        let wrongInput: [String] = [
            "",
            "[]  ",
            "__",
            "+"
        ]
        
        for key in wrongInput {
            let fileStatus = GitFileStatus(path: "", state: key)
            
            XCTAssert(fileStatus.hasChangesInIndex == false, "File state parsting failed. Should not have changes for key: \(key)")
            XCTAssert(fileStatus.hasChangesInWorktree == false, "File state parsting failed. Should not have changes for key: \(key)")
            
            XCTAssert(fileStatus.state.index == .unknown, "File state parsting failed. Incorrect status for key: \(key)")
            XCTAssert(fileStatus.state.worktree == .unknown, "File state parsting failed. Incorrect status for key: \(key)")
        }
    }
    
    func testZeroTerminatedOutputParsing() {
        let output = "M  file with spaces.txt\0R  new name.txt\0old name.txt\0?? Файл.txt\0"
        let statuses = StatusTask.parse(output: output)
        
        XCTAssert(statuses.count == 3, "Expected 3 statuses, got \(statuses.count)")
        
        XCTAssert(statuses[0].path == "file with spaces.txt", "A path with spaces must be kept as is")
        XCTAssert(statuses[0].originalPath == nil, "A modified file must have no original path")
        
        XCTAssert(statuses[1].path == "new name.txt", "A renamed file must have its new path")
        XCTAssert(statuses[1].originalPath == "old name.txt", "A renamed file must have its original path")
        XCTAssert(statuses[1].state.index == .renamed, "A renamed file must be renamed in the index")
        
        XCTAssert(statuses[2].path == "Файл.txt", "A non-ASCII path must not be escaped")
        XCTAssert(statuses[2].state.index == .untracked, "An untracked file must be untracked")
    }
    
    func testRenamedAndNonASCIIFiles() throws {
        let repository = try createEmptyRepositoryWithCommit()
        let path = try XCTUnwrap(repository.localPath)
        
        defer {
            FileManager.removeDirectory(atPath: path)
        }
        
        try FileManager.default.moveItem(atPath: "\(path)/tmp.file", toPath: "\(path)/renamed file.txt")
        try repository.add(files: ["tmp.file", "renamed file.txt"])
        try "".write(toFile: "\(path)/Файл.txt", atomically: true, encoding: .utf8)
        
        let files = try repository.listStatus().files
        
        let renamed = try XCTUnwrap(files.first { $0.path == "renamed file.txt" }, "The renamed file must be listed by its new path")
        XCTAssert(renamed.originalPath == "tmp.file", "The renamed file must have its original path")
        XCTAssert(renamed.state.index == .renamed, "The renamed file must be renamed in the index")
        
        let untracked = try XCTUnwrap(files.first { $0.path == "Файл.txt" }, "A non-ASCII path must not be escaped")
        XCTAssert(untracked.state.index == .untracked, "The new file must be untracked")
    }
}
