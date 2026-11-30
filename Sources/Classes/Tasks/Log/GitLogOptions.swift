//
//  GitLogOptions.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

/// A set of options used by the git log operation
public class GitLogOptions: ArgumentConvertible {
    /// Returns the default options for the log operation
    public static var `default`: GitLogOptions {
        return GitLogOptions()
    }
    
    public init() {
    }
    
    /// A number of commits to load. Default value is not specified that means there is not limit.
    public var limit: UInt?
    
    /// Limit the commits output to ones with author/committer header lines that match the specified pattern (regular expression).
    public var author: String?

    /// Show commits more recent than a specific date.
    public var after: Date?
    
    /// Show commits older than a specific date.
    public var before: Date?
    
    /// A reference (branch) to list log records for.
    ///
    /// When specified it is equivalent to the following command: git log `<remote_name>/<reference_name>`
    public var reference: Reference?
    
    /// Do not fetch commits with more than one parent
    public var noMerges: Bool = false
    
    /// Follow only the first parent of a merge commit, so the commits a merge brings are left out.
    ///
    /// This equals to git log `--first-parent`
    public var firstParent: Bool = false
    
    /// References to list log records for, with the commits reachable from them. Used when `reference` is not specified.
    ///
    /// A reference can be a local branch, a remote one (`origin/main`), a tag or a commit hash.
    /// When it is empty, but `excludedReferences` is not, the log is listed for `HEAD`.
    public var includedReferences: [String] = []
    
    /// References whose commits are left out of the log, with the commits reachable from them.
    ///
    /// Together with `includedReferences` it gives a range: `main` included and `release` excluded
    /// is equivalent to git log `release..main`.
    public var excludedReferences: [String] = []
    
    internal struct ReferenceComparator: ArgumentConvertible {
        var lhsReferenceName: String
        var rhsReferenceName: String
        
        func toArguments() -> [String] {
            return ["\(lhsReferenceName)..\(rhsReferenceName)"]
        }
    }
    
    internal var compareReference: ReferenceComparator?
    
    func toArguments() -> [String] {
        var arguments = [String]()
        
        if let limit = limit {
            arguments.append("-\(limit)")
        }
        
        if let after = after {
            arguments.append("--after=\"\(Formatter.iso8601.string(from: after))\"")
        }
        
        if let before = before {
            arguments.append("--before=\"\(Formatter.iso8601.string(from: before))\"")
        }
        
        if let author = author {
            arguments.append("--author=\"\(author)\"")
        }
        
        if noMerges {
            arguments.append("--no-merges")
        }
        
        if firstParent {
            arguments.append("--first-parent")
        }
        
        if let reference = reference {
            arguments.append(contentsOf: reference.toArguments())
        } else if let comparator = compareReference {
            arguments.append(contentsOf: comparator.toArguments())
        } else if !includedReferences.isEmpty || !excludedReferences.isEmpty {
            arguments.append(contentsOf: rangeArguments())
        }
        
        return arguments
    }
    
    private func rangeArguments() -> [String] {
        // With excluded references only git lists nothing, so HEAD is the one included
        var arguments = includedReferences.isEmpty ? ["HEAD"] : includedReferences
        arguments.append(contentsOf: excludedReferences.map { "^\($0)" })
        
        // A reference with the name of a file must not be read as a path
        arguments.append("--")
        
        return arguments
    }
}

// MARK: - Reference
public extension GitLogOptions {
    struct Reference: ArgumentConvertible {
        // MARK: - Init
        public init(name: String) {
            self.name = name
            self.remote = nil
        }
        
        public init(name: String, remote: RepositoryRemote) {
            self.name = name
            self.remote = remote
        }
        
        /// A name of a reference
        public var name: String
        
        /// A name of a remote. If a remote is not provided
        public var remote: RepositoryRemote?
        
        /// The first remote when a remote is not provided.
        internal var firstRemote: RepositoryRemote?
        
        func toArguments() -> [String] {
            if let remote = firstRemote {
                return ["\(remote.name)/\(name)"]
            } else if let remote = remote {
                return ["\(remote.name)/\(name)"]
            } else {
                return []
            }
        }
    }
}
