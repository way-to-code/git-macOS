//
//  ProcessSpawn.swift
//  Git-macOS
//
//  Copyright (c) Max A. Akhmatov
//
//  MIT License
//  For full license text, see LICENSE file in the repository root. 

import Foundation

#if os(OSX)
import Darwin.C
#else
import Glibc
#endif

/// Describes an error that can be raised by posix-spawn operation
///
/// - canNotOpenPipe: A pipe can not be opened for reading. Indicates an internal error.
/// - canNotCreatePosixSpawn: A posix spawn was not succeeded. Indicated an internal error.
public enum SpawnError: Error {
    case canNotOpenPipe(text: String, code: Int32)
    case canNotCreatePosixSpawn
    case noChildProcess(text: String, code: Int32)
    case childProcessFailure(text: String, code: Int32)
}

extension SpawnError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .canNotOpenPipe(let message, let code):
            return "Can not create a new pipe for reading. Error says: '\(message)'. Error code \(code)"
        case .canNotCreatePosixSpawn:
            return "Unable to posix_spawn. Aborted"
        case let .noChildProcess(message, code):
            return "waitpid() failed. No child process found. \(message). Error code \(code)"
        case let .childProcessFailure(message, code):
            return "waitpid() failed. Error says: '\(message)'. Error code \(code)"

        }
    }
}

public typealias OutputClosure = (String) -> Void
public typealias OutputCompletionClosure = () -> Void

final class ProcessSpawn {
    
    private static var bufferSize = 1024 * 8
    
    /// How long a cancelled process may take to stop before it is killed. A killed git leaves its lock files behind,
    /// so it is given enough time to stop on its own
    private static let terminationTimeout: TimeInterval = 10
    
    /// The signals that stop a process. A process never gets them blocked or ignored from the application
    private static let stopSignals = [SIGTERM, SIGINT, SIGHUP]
    
    /// When the signal to stop is sent again to a cancelled process that is still running
    private static let terminationRetryDelays: [TimeInterval] = [0.05, 0.2, 0.5, 1, 2]
    
    /// The arguments to be executed.
    let args: [String]
    
    /// Closure to be executed when there is
    /// some data on the standard output.
    private var output: OutputClosure?
    
    /// Closure to be executed when there is some data on the error output.
    private var errorOutput: OutputClosure?
    
    /// The PID of the child process.
    private(set) var pid: pid_t = 0
    
    /// Process terminatation status
    private(set) var terminationStatus: Int32 = 0
    
    /// Determines a process id created by this process
    private(set) var processId: Int32
    
    /// The TID of the thread which will read streams.
    #if os(OSX)
    private(set) var tid: pthread_t? = nil
    private var childFDActions: posix_spawn_file_actions_t? = nil
    #else
    private(set) var tid = pthread_t()
    private var childFDActions = posix_spawn_file_actions_t()
    #endif
    
    /// The state of a process shared between the thread that runs it, the thread that reads its output and a thread that cancels it
    private final class State {
        private let lock = NSLock()
        private var _isCancelled: Bool = false
        private var _isFinished: Bool = false
        
        /// Indicates whether the process has exited and its status has been collected
        var isFinished: Bool {
            lock.lock()
            defer { lock.unlock() }
            return _isFinished
        }
        
        /// Marks the process as cancelled. Returns false when it has already been cancelled or has finished
        func cancel() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            
            guard !_isCancelled && !_isFinished else { return false }
            
            _isCancelled = true
            return true
        }
        
        func finish() {
            lock.lock()
            defer { lock.unlock() }
            _isFinished = true
        }
    }
    
    /// Payload information to be passed to a posix thread
    private final class Payload {
        let pipe: Pipe
        let errorPipe: Pipe
        let output: OutputClosure?
        let errorOutput: OutputClosure?
        let state: State
        
        init(
            pipe: Pipe,
            errorPipe: Pipe,
            output: OutputClosure?,
            errorOutput: OutputClosure?,
            state: State
        ) {
            self.pipe = pipe
            self.errorPipe = errorPipe
            self.output = output
            self.errorOutput = errorOutput
            self.state = state
        }
    }
    
    /// An output of a process as it is read
    private struct PipeReader {
        let pipe: Pipe
        let output: OutputClosure?
        
        /// Indicates whether the process and the processes it has started have closed the output
        private(set) var isEnded = false
        
        /// Bytes of a character split between two reads wait for the rest of it
        private var pendingBytes: [UInt8] = []
        
        init(pipe: Pipe, output: OutputClosure?) {
            self.pipe = pipe
            self.output = output
        }
        
        mutating func receive(_ bytes: UnsafeBufferPointer<UInt8>) {
            pendingBytes.append(contentsOf: bytes)
            
            let completeLength = ProcessSpawn.completeUTF8Length(of: pendingBytes)
            guard completeLength > 0 else { return }
            
            // Decode the bytes as they are: an output may contain NUL characters (e.g. git status -z)
            output?(String(decoding: pendingBytes[0..<completeLength], as: UTF8.self))
            pendingBytes.removeFirst(completeLength)
        }
        
        mutating func end() {
            if !pendingBytes.isEmpty {
                output?(String(decoding: pendingBytes, as: UTF8.self))
                pendingBytes.removeAll()
            }
            
            pipe.closePipe(.read)
            isEnded = true
        }
    }
    
    private let state = State()
    
    private var threadPayload: Payload!
    private var threadPayloadRef: UnsafeMutablePointer<Payload>!
    private let workingPath: String?
    
    private let pipe: Pipe
    private let errorPipe: Pipe
    
    /// Starts a process whose error output goes to the same closure as the standard one
    public convenience init(
        args: [String],
        envs: [String],
        workingPath: String?,
        output: OutputClosure? = nil
    ) throws {
        try self.init(args: args, envs: envs, workingPath: workingPath, output: output, errorOutput: output)
    }
    
    /// - Parameters:
    ///   - output: Gets the standard output of the process as it is written
    ///   - errorOutput: Gets the error output of the process as it is written
    ///   - outputPath: A file the standard output is written into as it is, byte for byte. `output` gets nothing then
    ///   - inputPath: A file the process reads as its standard input. Without it the process has the input of
    ///     the application
    public init(
        args: [String],
        envs: [String],
        workingPath: String?,
        output: OutputClosure?,
        errorOutput: OutputClosure?,
        outputPath: String? = nil,
        inputPath: String? = nil
    ) throws {
        (self.args, self.output, self.workingPath) = (args, output, workingPath)
        self.errorOutput = errorOutput
        
        // Asked before the pipes are made: a pipe takes the number of an input that is closed
        let hasInput = fcntl(STDIN_FILENO, F_GETFD) != -1
        
        pipe = try Pipe()
        errorPipe = try Pipe()
        
        posix_spawn_file_actions_init(&childFDActions)
        if let outputPath {
            posix_spawn_file_actions_addopen(&childFDActions, STDOUT_FILENO, outputPath, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        } else {
            posix_spawn_file_actions_adddup2(&childFDActions, pipe.getPipe(.write), STDOUT_FILENO)
        }
        posix_spawn_file_actions_adddup2(&childFDActions, errorPipe.getPipe(.write), STDERR_FILENO)
        
        // The ends of the pipes are not closed here one by one: every descriptor but the three is closed in the process
        // anyway, and a pipe may have the number of an output the application has closed, which must stay open
        
        // The process gets its own outputs and the input only: every other descriptor is closed in it. A pipe of another
        // process started at the same time would stay open in this one otherwise, and that output would end only when
        // this process ends.
        if let inputPath {
            posix_spawn_file_actions_addopen(&childFDActions, STDIN_FILENO, inputPath, O_RDONLY, 0)
        } else if hasInput {
            posix_spawn_file_actions_addinherit_np(&childFDActions, STDIN_FILENO)
        } else {
            // An input that is closed can not be inherited, and the process would not start: it gets an empty one
            posix_spawn_file_actions_addopen(&childFDActions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        }
        
        let argv: [UnsafeMutablePointer<CChar>?] = args.map { $0.withCString(strdup) }
        let envp: [UnsafeMutablePointer<CChar>?] = envs.map { $0.withCString(strdup) }
        defer { for case let arg? in argv { free(arg) } }
        defer { for case let env? in envp { free(env) } }
        
        // Start the process in a process group of its own, so a cancellation reaches the processes it starts too
        var attributes: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attributes)
        posix_spawnattr_setpgroup(&attributes, 0)
        defer { posix_spawnattr_destroy(&attributes) }
        
        // A process gets the blocked signals of the thread that starts it. The threads of a dispatch queue, of an
        // operation queue and of Swift concurrency block SIGTERM, and a process started from them would never get
        // a cancellation, so the signals that stop a process are unblocked and get their default action back.
        // The other signals stay as they are: the same threads block SIGALRM, git does not write a part of its
        // progress then, and the output of git must stay the same.
        var blockedSignals = sigset_t()
        pthread_sigmask(SIG_BLOCK, nil, &blockedSignals)
        
        var defaultSignals = sigset_t()
        sigemptyset(&defaultSignals)
        
        for signal in ProcessSpawn.stopSignals {
            sigdelset(&blockedSignals, signal)
            sigaddset(&defaultSignals, signal)
        }
        
        posix_spawnattr_setsigmask(&attributes, &blockedSignals)
        posix_spawnattr_setsigdefault(&attributes, &defaultSignals)
        
        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT
        posix_spawnattr_setflags(&attributes, Int16(flags))
        
        guard posix_spawn(&pid, argv[0], &childFDActions, &attributes, argv + [nil], envp + [nil]) == 0 else {
            throw SpawnError.canNotCreatePosixSpawn
        }
        
        posix_spawn_file_actions_destroy(&childFDActions)
        childFDActions = nil
        
        processId = pid
    }
    
    deinit {
        if let threadPayloadRef {
            threadPayloadRef.deinitialize(count: 1)
            threadPayloadRef.deallocate()
        }
        
        if childFDActions != nil {
            posix_spawn_file_actions_destroy(&childFDActions)
            childFDActions = nil
        }
    }
    
    func run() throws {
        defer { state.finish() }
        
        readStream()
        terminationStatus = try waitSpawn(pid: pid)
    }
    
    /// Stops the process and the processes it has started. Once they exit, their output ends, and the thread reading it
    /// finishes on its own. A process that does not stop in time is killed.
    func cancel() {
        guard state.cancel() else { return }
        
        let pid = self.pid
        let state = self.state
        
        kill(-pid, SIGTERM)
        
        // A process that is being started at the moment of the signal may miss it, so the signal is repeated
        for delay in ProcessSpawn.terminationRetryDelays {
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
                guard !state.isFinished else { return }
                
                kill(-pid, SIGTERM)
            }
        }
        
        DispatchQueue.global().asyncAfter(deadline: .now() + ProcessSpawn.terminationTimeout) {
            guard !state.isFinished else { return }
            
            kill(-pid, SIGKILL)
        }
    }
    
    private func WIFEXITED(_ status: Int32) -> Bool {
        return _WSTATUS(status) == 0
    }
    
    private func _WSTATUS(_ status: Int32) -> Int32 {
        return status & 0x7f
    }
    
    private func WEXITSTATUS(_ status: Int32) -> Int32 {
        return (status >> 8) & 0xff
    }
    
    private func WTERMSIG(_ status: Int32) -> Int32 {
        return status & 0x7f
    }
    
    private func WIFSIGNALED(_ status: Int32) -> Bool {
        return (_WSTATUS(status) != 0) && (_WSTATUS(status) != 0x7f)
    }
    
    private func waitSpawn(pid: pid_t) throws -> Int32 {
        var status: CInt = 0
        
        while waitpid(pid, &status, 0) < 0 {
            switch errno {
            case EINTR:
                continue
                
            case ECHILD:
                throw SpawnError.noChildProcess(text: "PID: \(pid); ECHILD", code: ECHILD)
                
            default:
                let error = String(cString: strerror(errno))
                throw SpawnError.childProcessFailure(text: error, code: errno)
            }
        }
        
        if WIFEXITED(status) {
            return WEXITSTATUS(status)
        }
        
        if WIFSIGNALED(status) {
            return WTERMSIG(status)
        }
        
        return -1
    }
    
    /// Returns the length of the longest prefix of the given bytes that does not end in the middle of a UTF-8 character
    static func completeUTF8Length(of bytes: [UInt8]) -> Int {
        guard !bytes.isEmpty else { return 0 }
        
        // A character takes up to 4 bytes, so only the last 3 bytes may start an incomplete one
        for distance in 1...min(3, bytes.count) {
            let byte = bytes[bytes.count - distance]
            
            // Skip continuation bytes (10xxxxxx) to find the first byte of the last character
            guard byte & 0b1100_0000 == 0b1000_0000 else {
                let length: Int
                
                if byte & 0b1000_0000 == 0 {
                    length = 1
                } else if byte & 0b1110_0000 == 0b1100_0000 {
                    length = 2
                } else if byte & 0b1111_0000 == 0b1110_0000 {
                    length = 3
                } else {
                    length = 4
                }
                
                return distance < length ? bytes.count - distance : bytes.count
            }
        }
        
        return bytes.count
    }
    
    func readStream() {
        func callback(x: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer? {
            let payload = x.assumingMemoryBound(to: Payload.self).pointee
            
            // The error output goes first: a process writes it at once, and the standard one when it has enough of it
            var readers = [
                PipeReader(pipe: payload.errorPipe, output: payload.errorOutput),
                PipeReader(pipe: payload.pipe, output: payload.output)
            ]
            
            for reader in readers {
                reader.pipe.closePipe(.write)
            }
            
            let bufferSize: size_t = ProcessSpawn.bufferSize
            let dynamicBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { dynamicBuffer.deallocate() }
            
            // Read until the process and the processes it has started close their outputs, even after a cancellation:
            // they are stopped then, and the outputs end soon
            while readers.contains(where: { !$0.isEnded }) {
                var descriptors = readers.map {
                    pollfd(fd: $0.isEnded ? -1 : $0.pipe.getPipe(.read), events: Int16(POLLIN), revents: 0)
                }
                
                guard poll(&descriptors, nfds_t(descriptors.count), -1) >= 0 else {
                    if errno == EINTR { continue }
                    
                    break
                }
                
                for index in readers.indices where descriptors[index].revents != 0 {
                    let readBytes = read(descriptors[index].fd, dynamicBuffer, bufferSize)
                    
                    if readBytes > 0 {
                        readers[index].receive(UnsafeBufferPointer(start: dynamicBuffer, count: readBytes))
                    } else if readBytes == 0 || errno != EINTR {
                        readers[index].end()
                    }
                }
            }
            
            for index in readers.indices where !readers[index].isEnded {
                readers[index].end()
            }
            
            return nil
        }
        
        threadPayload = Payload(pipe: pipe, errorPipe: errorPipe, output: output, errorOutput: errorOutput, state: state)
        threadPayloadRef = UnsafeMutablePointer<Payload>.allocate(capacity: 1)
        threadPayloadRef.initialize(to: threadPayload)
        
        pthread_create(&tid, nil, callback, threadPayloadRef)
        
        if let tid = tid {
            // Wait for the thread to be executed
            pthread_join(tid, nil)
        }
    }
}

// MARK: - Pipe
fileprivate final class Pipe {
    enum PipeType {
        case read
        case write
    }
    
    /// Pipes: 0 - for reading, 1: - for writing
    private var outputPipe: [Int32]
    private let lock: NSLock
    
    init() throws {
        lock = NSLock()
        outputPipe = [-1, -1]
        
        if pipe(&outputPipe) < 0 {
            if let message = strerror(errno) {
                throw SpawnError.canNotOpenPipe(text: String(cString: message), code: errno)
            } else {
                throw SpawnError.canNotOpenPipe(text: "Undefined error", code: errno)
            }
        }
    }
    
    deinit {
        closePipe(.read)
        closePipe(.write)
    }
    
    func getPipe(_ type: PipeType) -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        
        switch type {
        case .read:
            return outputPipe[0]
        case .write:
            return outputPipe[1]
        }
    }
    
    func closePipe(_ type: PipeType) {
        lock.lock()
        defer { lock.unlock() }
        
        switch type {
        case .read:
            if outputPipe[0] != -1 {
                close(outputPipe[0])
                outputPipe[0] = -1
            }
            
        case .write:
            if outputPipe[1] != -1 {
                close(outputPipe[1])
                outputPipe[1] = -1
            }
        }
    }
}
