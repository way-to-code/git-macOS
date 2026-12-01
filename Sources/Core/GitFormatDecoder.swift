//
//  GitFormatDecoder.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

class GitFormatDecoder {

    /// A record of the output of git that can not be read
    struct UnreadableRecord: Error {
        let record: String
    }
    
    /// Indicates whether a record that is read, but lacks a value its object needs, is left out.
    /// Otherwise it is an error
    var skipsIncompleteRecords = false
    
    // MARK: - Public
    /// Converts an output provided by git command line (with outputWriter formatter) to an array of objects
    func decode<T: Decodable>(_ formatOutput: String) throws -> [T] {
        guard formatOutput.count > 0 else {
            // empty output, fallback
            return []
        }
        
        var objects = [T]()
        
        // remove trailing newlines and whitespaces
        let records = formatOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        
        for record in records.components(separatedBy: GitFormatEncoder.lineSeparator) {
            guard record.count > 0 else { continue }
            
            // before decoding a record from JSON, we must ensure, it is properly escaped
            let data = Data(escapedSequence(record).utf8)
            
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            
            do {
                objects.append(try decoder.decode(T.self, from: data))
            } catch {
                // What is not a record at all is never left out: the records after it may be wrong too
                let isRead = (try? JSONSerialization.jsonObject(with: data)) != nil
                
                guard isRead && skipsIncompleteRecords else {
                    throw UnreadableRecord(record: record)
                }
            }
        }
        
        return objects
    }
    
    func decode<T: Decodable>(_ formatOutput: String) throws -> T? {
        let objects: [T] = try decode(formatOutput)
        return objects.first
    }
    
    /// Escapes a string obtained from git command line tool built with --format option
    ///
    /// - Parameter sequence: A string that needs to be escaped for JSON format
    /// - Returns: A JSON-escaped string
    func escapedSequence(_ sequence: String) -> String {
        let sequence = sequence.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // see https://www.json.org: a backslash, a quote and every control character must be escaped, a solidus may stay as it is
        var escaped = String.UnicodeScalarView()
        
        for scalar in sequence.unicodeScalars {
            switch scalar {
            case "\\":
                escaped.append(contentsOf: "\\\\".unicodeScalars)
                
            case "\"":
                escaped.append(contentsOf: "\\\"".unicodeScalars)
                
            case "\n":
                escaped.append(contentsOf: "\\n".unicodeScalars)
                
            case "\t":
                escaped.append(contentsOf: "\\t".unicodeScalars)
                
            case "\r":
                escaped.append(contentsOf: "\\r".unicodeScalars)
                
            case _ where scalar.value < 0x20:
                escaped.append(contentsOf: String(format: "\\u%04x", scalar.value).unicodeScalars)
                
            default:
                escaped.append(scalar)
            }
        }
        
        // at last, replace special quotes to a normal quotes
        return String(escaped).replacingOccurrences(of: GitFormatEncoder.quotes, with: "\"")
    }
}
