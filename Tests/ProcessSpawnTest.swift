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
}
