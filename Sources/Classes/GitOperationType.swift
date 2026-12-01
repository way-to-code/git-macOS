//
//  GitOperationType.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root.

import Foundation

/// The type of an operation of git that stopped in a repository and waits to be continued or aborted, as `git status`
/// tells it.
///
/// It is the state of the repository, not a task of a `GitRepository` object: another git client may have started it.
public enum GitOperationType: Sendable {
    
    /// A merge stopped on conflicts or before its commit.
    case merge
    
    /// A merge with `--squash` whose changes are not committed yet. `git status` does not tell it: it is known by
    /// the message git keeps for its commit.
    case squashMerge
    
    /// A cherry pick stopped on conflicts, or a sequence of picks stopped between two of them.
    case cherryPick
    
    /// A revert stopped on conflicts, or a sequence of reverts stopped between two of them.
    case revert
    
    /// A rebase, interactive or not.
    case rebase
    
    /// Patches applied from a mailbox with `git am`.
    case applyMailbox
}
