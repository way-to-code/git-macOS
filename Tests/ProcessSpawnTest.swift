//
//  ProcessSpawnTest.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import XCTest
import Git

class ProcessSpawnTest: XCTestCase {
    
    func testCompleteUTF8Length() {
        let text = Array("aФ€😀".utf8)
        
        // "a" is 1 byte, "Ф" is 2 bytes, "€" is 3 bytes, "😀" is 4 bytes
        XCTAssert(ProcessSpawn.completeUTF8Length(of: []) == 0, "Empty bytes have no complete characters")
        XCTAssert(ProcessSpawn.completeUTF8Length(of: text) == text.count, "Complete characters must be kept whole")
        XCTAssert(ProcessSpawn.completeUTF8Length(of: Array(text[0..<2])) == 1, "A half of a 2-byte character must wait")
        XCTAssert(ProcessSpawn.completeUTF8Length(of: Array(text[0..<5])) == 3, "A part of a 3-byte character must wait")
        XCTAssert(ProcessSpawn.completeUTF8Length(of: Array(text[0..<9])) == 6, "A part of a 4-byte character must wait")
        XCTAssert(ProcessSpawn.completeUTF8Length(of: Array("a\0b".utf8)) == 3, "NUL is a complete character")
    }
    
    func testOutputKeepsCharactersSplitBetweenReads() throws {
        // Each "€" takes 3 bytes, and the output is read in chunks of a size not divisible by 3,
        // so many characters are cut between two chunks
        let count = 30000
        let script = "i=0; while [ $i -lt \(count) ]; do printf '€'; i=$((i+1)); done; printf 'a\\000b'"
        
        var output = ""
        let process = try ProcessSpawn(args: ["/bin/sh", "-c", script], envs: [], workingPath: nil) { chunk in
            output.append(chunk)
        }
        
        try process.run()
        
        XCTAssert(output == String(repeating: "€", count: count) + "a\0b", "The output must keep every character and NUL")
        XCTAssertFalse(output.contains("\u{FFFD}"), "The output must have no replacement characters")
    }
    
    func testCancelStopsProcess() throws {
        let process = try ProcessSpawn(args: ["/bin/sh", "-c", "sleep 30"], envs: [], workingPath: nil)
        
        try assertRunReturns(after: { process.cancel() }, process: process)
        XCTAssert(process.terminationStatus == SIGTERM, "The process must be stopped by SIGTERM")
    }
    
    func testCancelStopsProcessStartedFromDispatchQueue() {
        // A thread of a dispatch queue blocks SIGTERM, and the process must not get that from the thread that starts it.
        // This is how the library is used: a repository method is called from a background queue
        let started = expectation(description: "The process starts")
        let finished = expectation(description: "The run returns")
        var process: ProcessSpawn?
        
        DispatchQueue.global().async {
            process = try? ProcessSpawn(args: ["/bin/sh", "-c", "sleep 30"], envs: [], workingPath: nil)
            started.fulfill()
            
            try? process?.run()
            finished.fulfill()
        }
        
        wait(for: [started], timeout: 5)
        process?.cancel()
        
        // Less than the time after which a process that has not stopped is killed
        wait(for: [finished], timeout: 2)
        XCTAssert(process?.terminationStatus == SIGTERM, "The process must be stopped by SIGTERM")
    }
    
    func testProcessKeepsOtherBlockedSignalsOfStartingThread() {
        // Only the signals that stop a process are unblocked. SIGALRM stays blocked when the starting thread blocks it:
        // git writes more progress lines otherwise, and its output must not depend on this
        let finished = expectation(description: "The run returns")
        var output = ""
        var status: Int32 = -1
        
        Thread.detachNewThread {
            var signals = sigset_t()
            sigemptyset(&signals)
            sigaddset(&signals, SIGALRM)
            pthread_sigmask(SIG_BLOCK, &signals, nil)
            
            // The shell sends SIGALRM to itself, and goes on only when the signal is blocked
            let process = try? ProcessSpawn(args: ["/bin/sh", "-c", "kill -ALRM $$; printf alive"], envs: [], workingPath: nil) { chunk in
                output.append(chunk)
            }
            
            try? process?.run()
            status = process?.terminationStatus ?? -1
            finished.fulfill()
        }
        
        wait(for: [finished], timeout: 5)
        XCTAssert(output == "alive" && status == 0, "The process must keep SIGALRM blocked")
    }
    
    func testCancelStopsProcessesStartedByProcess() throws {
        // The background sleep keeps the output open after the shell exits, unless it is stopped too
        let process = try ProcessSpawn(args: ["/bin/sh", "-c", "sleep 30 & wait"], envs: [], workingPath: nil)
        
        try assertRunReturns(after: { process.cancel() }, process: process)
    }
    
    func testCancelAfterFinishDoesNothing() throws {
        let process = try ProcessSpawn(args: ["/bin/sh", "-c", "printf done"], envs: [], workingPath: nil)
        
        try process.run()
        process.cancel()
        
        XCTAssert(process.terminationStatus == 0, "A finished process must keep its status")
    }
    
    /// Runs the process on another thread, does the action once it has started, and checks that the run returns soon
    private func assertRunReturns(after action: @escaping () -> Void, process: ProcessSpawn) throws {
        let finished = expectation(description: "The run returns")
        
        DispatchQueue.global().async {
            try? process.run()
            finished.fulfill()
        }
        
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3, execute: action)
        
        wait(for: [finished], timeout: 5)
    }
}
