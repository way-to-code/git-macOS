//
//  ArgumentConvertible.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

class LogTask: RepositoryTask, TaskRequirable {
    var name: String {
        return "log"
    }
    
    /// The fields of a record in the order of `GitLogRecord.init`: the hash, the abbreviated hash, the author name
    /// and email, the subject, the parent hashes, the raw body, the committer date as a UNIX timestamp, the reference names
    private static let fields = ["%H", "%h", "%an", "%ae", "%s", "%P", "%B", "%ct", "%D"]
    
    private(set) var records = GitLogRecordList([])
    
    required override init(owner: GitRepository, options: ArgumentConvertible) {
        super.init(owner: owner, options: [])
        
        // The fields and the records are separated by NUL, which a commit message can not contain,
        // so a message is read as it is, whatever characters it has
        add(["-z", "--format=\(LogTask.fields.joined(separator: "%x00"))"])
        add(options.toArguments())
    }
    
    func handle(output: String) {
    }
    
    func handle(errorOutput: String) {
    }
    
    func finish(terminationStatus: Int32) throws {
        guard terminationStatus == 0 else {
            throw GitError.logError(message: output ?? "Unknown error")
        }
        
        records = GitLogRecordList(LogTask.records(from: standardOutput ?? ""))
    }
    
    /// Reads the records from the output of git log with the format of this task
    static func records(from output: String) -> [GitLogRecord] {
        // Split by bytes: a NUL followed by a combining mark would be one character for a string
        let values = output.utf8.split(separator: 0, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        let fieldCount = fields.count
        
        var records = [GitLogRecord]()
        records.reserveCapacity(values.count / fieldCount)
        
        // The output ends with a NUL after the last record, so an empty value is left after the records
        var index = 0
        
        while index + fieldCount <= values.count {
            let date = TimeInterval(values[index + 7]) ?? 0
            
            records.append(GitLogRecord(hash: values[index],
                                        shortHash: values[index + 1],
                                        authorName: values[index + 2],
                                        authorEmail: values[index + 3],
                                        subject: values[index + 4],
                                        parentHashes: values[index + 5],
                                        body: values[index + 6],
                                        commiterDate: Date(timeIntervalSince1970: date),
                                        refNames: values[index + 8]))
            
            index += fieldCount
        }
        
        return records
    }
}
