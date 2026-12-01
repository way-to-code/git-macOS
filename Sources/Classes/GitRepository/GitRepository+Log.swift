//
//  GitRepository.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

public extension GitRepository {
    
    func listLogRecords(options: GitLogOptions = GitLogOptions.default) throws -> GitLogRecordList {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        // Check whether a reference is provided
        if let reference = options.reference, reference.remote == nil {
            // Reference is provided, but it is required to take the first available remote
            let remotes = try listRemotes()
            
            if let remote = remotes.remotes.first {
                options.reference?.firstRemote = remote
            }
        }
        
        let task = LogTask(owner: self, options: options)
        
        do {
            try task.run()
        } catch {
            // A branch without commits and a reference that does not exist have nothing to list,
            // and git says so with an error
            guard hasMissingReference(options) else {
                throw error
            }
        }
        
        return task.records
    }
    
    func retrieveLogRecordsComparison(options: GitLogCompareOptions) throws -> GitLogRecordList {
        try ensureNoActiveOperations()
        try validateLocalPath()
        
        var shouldFetch = false
        
        let lhs = options.lhsReference
        let rhs = options.rhsReference
        
        var lhsReferenceName: String!
        var rhsReferenceName: String!
        
        if let lhs = lhs {
            if lhs.name == GitLogCompareOptions.Reference.mergeHead || lhs.name == GitLogCompareOptions.Reference.head {
                lhsReferenceName = lhs.name
            } else if let remote = lhs.direction.remote {
                shouldFetch = true
                lhsReferenceName = "\(remote.name)/\(lhs.name)"
            } else if lhs.direction.isLocal {
                lhsReferenceName = lhs.name
            }
        }
        
        if let rhs = rhs {
            if rhs.name == GitLogCompareOptions.Reference.mergeHead || rhs.name == GitLogCompareOptions.Reference.head {
                rhsReferenceName = rhs.name
            } else if let remote = rhs.direction.remote {
                shouldFetch = true
                rhsReferenceName = "\(remote.name)/\(rhs.name)"
            } else if rhs.direction.isLocal {
                rhsReferenceName = rhs.name
            }
        }
        
        if shouldFetch {
            switch options.fetchStrategy {
            case .fetchRemotesBeforeComparison(false):
                let fetchOptions = GitFetchOptions.default
                fetchOptions.force = false
                
                try fetchRemotes(options: fetchOptions)
                
            case .fetchRemotesBeforeComparison(true):
                let fetchOptions = GitFetchOptions.default
                fetchOptions.force = true
                
                try fetchRemotes(options: fetchOptions)
                
            default:
                break
            }
        }
        
        if lhsReferenceName == nil || rhsReferenceName == nil {
            guard let activeReference = try listReferences().currentReference else {
                // Fallback, as the current reference can not be obtained
                return GitLogRecordList()
            }
            
            if lhsReferenceName == nil {
                lhsReferenceName = activeReference.name.localName
            }
            
            if rhsReferenceName == nil, let remote = try listRemotes().remotes.first {
                rhsReferenceName = "\(remote.name)/\(activeReference.name.localName)"
            }
        }
        
        guard lhsReferenceName != nil, rhsReferenceName != nil else {
            return GitLogRecordList()
        }
        
        let logOptions = GitLogOptions()
        logOptions.compareReference = .init(lhsReferenceName: lhsReferenceName, rhsReferenceName: rhsReferenceName)
        return try listLogRecords(options: logOptions)
    }
}

// MARK: - Private
private extension GitRepository {
    
    /// Whether a reference the log is asked about does not exist. A log asked about none reads the current branch
    func hasMissingReference(_ options: GitLogOptions) -> Bool {
        let names: [String]
        
        if let reference = options.reference {
            names = reference.toArguments()
        } else if let comparator = options.compareReference {
            names = [comparator.lhsReferenceName, comparator.rhsReferenceName]
        } else {
            let included = options.includedReferences.isEmpty ? ["HEAD"] : options.includedReferences
            
            names = included + options.excludedReferences
        }
        
        return (names.isEmpty ? ["HEAD"] : names).contains { (try? referenceExists($0)) == false }
    }
}
