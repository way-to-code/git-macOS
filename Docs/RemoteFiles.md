# Remote files

`GitRemoteFiles` reads and changes a few files of a branch of a remote repository without bringing the whole
repository to the disk.

Use it when a program needs one configuration file, a handful of files or one folder of a large repository: to
read them, or to change them and push the change. For everything else, such as a status, a merge or a switch
between branches, clone the repository with `GitRepository`.

- [A quick example](#a-quick-example)
- [How it works](#how-it-works)
- [The calls](#the-calls)
- [Downloading: one file, several files, a folder](#downloading-one-file-several-files-a-folder)
- [Seeing what is changed and committing](#seeing-what-is-changed-and-committing)
- [Pushing](#pushing)
- [A log of what git does](#a-log-of-what-git-does)
- [Samples of usage](#samples-of-usage)
- [What it is not](#what-it-is-not)

## A quick example

```swift
let files = try GitRemoteFiles(url: URL(string: "https://example.com/project.git")!)

try files.open(branch: "main")
try files.download("config/app.plist")

// The file is at files.folder/config/app.plist now. Change it by any means.

try files.commit("config/app.plist", message: "Change the configuration")
try files.push()
```

## How it works

The object keeps a folder of its own. `open(branch:)` fetches the last commit of the branch and the names of its
files, but not their content. A file comes to the disk only when it is downloaded.

```mermaid
sequenceDiagram
    participant P as Your code
    participant F as GitRemoteFiles
    participant S as Server

    P->>F: open(branch: "main")
    F->>S: the last commit and the names of the files
    S-->>F: no content of files
    P->>F: list("config")
    F-->>P: the files of the folder, none on the disk
    P->>F: download("config/app.plist", "localizations")
    F->>S: one request for every file that is asked
    S-->>F: the content of these files
    F-->>P: the files, now in the folder
    Note over P: the files are changed in the folder
    P->>F: commit("config/app.plist", message:)
    Note over F: a commit of this file alone, made on the disk
    P->>F: push()
    F->>S: the commit
```

What is on the disk at each step, for a repository of thousands of files:

```mermaid
flowchart LR
    A["after open<br/>the names of the files<br/>no file in the folder"] --> B["after download<br/>the asked files<br/>in the folder"]
    B --> C["after commit<br/>the same files<br/>the branch is one commit ahead"]
    C --> D["after push<br/>the server has the commit"]
```

The folder is removed when the object is released.

## The calls

| Call | What it does | Asks the server |
|---|---|---|
| `open(branch:)` | Connects to a branch. The first call, made once | yes |
| `list(_:)` | Lists the files the branch has, downloaded or not | no |
| `download(_:)` | Brings files and folders to the disk | yes, once for a call |
| `changes()` | Finds the files of the folder that are not what the branch has | no |
| `commit(_:message:)` | Makes a commit of the named files | no |
| `push(options:)` | Sends the commits to the server | yes |
| `cancel()` | Stops the call that is running, from another thread | no |

Every call returns when git has finished and throws when git fails. One call runs at a time: do not use one object
from two threads at once.

A path is always relative to the root of the repository, with `/` between the folders: `config/app.plist`.

## Downloading: one file, several files, a folder

One call covers all three. A path may be a file or a folder, and a folder stands for every file in it, however
deep.

```swift
// One file
try files.download("config/app.plist")

// Several files
try files.download("config/app.plist", "config/info.plist")

// A folder
try files.download("localizations")

// All of them together
try files.download("config/app.plist", "localizations")
```

**Name everything that is needed in one call.** Every call of `download` is one request to the server, however many
paths it has. Five files in five calls are five requests; five files in one call are one.

```mermaid
flowchart TB
    subgraph one["One call for five files"]
        direction LR
        a1["download(a, b, c, d, e)"] --> s1["1 request"]
    end
    subgraph five["Five calls"]
        direction LR
        a2["download(a)<br/>download(b)<br/>..."] --> s2["5 requests"]
    end
```

To choose the files first, list them. `list` asks nothing of the server, and each file tells whether it is on the
disk already:

```swift
let strings = try files.list("localizations").filter { $0.path.hasSuffix(".strings") }

try files.download(strings)
```

Rules worth knowing:

- `download` returns the files that are on the disk now, in the order of the paths.
- A file that is on the disk already is not asked again and is not written over, so a file you have changed keeps
  its changes.
- When the branch has nothing at a path, the call throws and writes no file at all.
- A file is written byte for byte as git keeps it. An executable stays executable.

## Seeing what is changed and committing

There is no index. A commit takes the files that are named in it, as they are on the disk at that moment, and
nothing else.

```swift
try files.commit("config/app.plist", message: "Change the configuration")
```

`changes()` plays the part of `git status`: it finds every file of the folder that is not what the branch has.

```swift
for change in try files.changes() {
    print(change.kind, change.path)     // modified config/app.plist
}
```

To commit everything that is changed, pass the changes. The choice stays in the code:

```swift
let changes = try files.changes()

try files.commit(changes, message: "Change the configuration")
```

A new file is put into the folder by its path and is named in a commit:

```swift
let url = files.folder.appendingPathComponent("config/new.plist")

try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try data.write(to: url)

try files.commit("config/new.plist", message: "Add a configuration")
```

Rules worth knowing:

- Every other file of the branch stays in the commit as it is, on the disk or not. No file is deleted.
- A named file the branch does not have is added. A named file that is what the branch has is left out.
- When no named file differs from the branch, the call throws: there is nothing to commit.
- A file keeps the mode it has in the branch. A new file is an ordinary one.
- No hook of git runs.
- `changes()` looks at every file of the folder, so a file that got there by accident is told as added. It gets
  into a commit only when it is named.

## Pushing

```swift
try files.push()
```

A server may take words for its hooks, as `git push --push-option` passes them:

```swift
let options = GitRemoteFilesPushOptions()
options.parameters = ["a-word-for-the-server"]

try files.push(options: options)
```

When the branch of the server has got other commits by then, the server refuses and the call throws. Make the
changes again in a new object: it starts from the branch as it is now.

## A log of what git does

Pass a closure when the object is made to get every command of git as it goes.

```swift
let files = try GitRemoteFiles(url: url) { progress in
    switch progress {
    case .willRun(let arguments):
        log("git " + arguments.joined(separator: " "))

    case .output(let text):
        log(text)

    case .didRun(let command):
        log("status \(command.terminationStatus)")
    }
}
```

A command is told in this order: `willRun`, every `output` of it, `didRun`. By the time a call of the object
returns, the closure has got everything of that call. The password of the credentials provider is masked.

The same log is there for a usual repository: set `progressHandler` of a `GitRepository`.

The closure is called while the call runs, and may be called on another thread than the call, never on two at
once. Go to the main thread yourself before touching the interface, and do not call the object from the closure.

## Samples of usage

Short answers to "how do I…". Each one starts from an opened object:

```swift
let files = try GitRemoteFiles(url: url, credentials: credentials)
try files.open(branch: "main")
```

### Read one file

```swift
let file = try files.download("config/app.plist").first!
let data = try Data(contentsOf: file.url)
```

### Read several files in one request

```swift
let downloaded = try files.download("config/app.plist", "config/info.plist", "version.txt")

for file in downloaded {
    print(file.path, file.url.path)
}
```

### Read a whole folder

```swift
let strings = try files.download("localizations")
```

### Read only some files of a folder

List the folder, choose, and download what is chosen. The list costs nothing; the download is one request.

```swift
let english = try files.list("localizations").filter { $0.path.contains("/en.lproj/") }

try files.download(english)
```

### Find out whether the branch has a file, without downloading it

```swift
let hasFile = try !files.list("config/app.plist").isEmpty
```

### See what is in a folder and what of it is on the disk already

```swift
for file in try files.list("config") {
    print(file.isDownloaded ? "on the disk" : "on the server", file.path)
}
```

### Download the rest of a folder

Files that are on the disk already are skipped, so this asks only for the ones that are not:

```swift
try files.download(try files.list("config").filter { !$0.isDownloaded })
```

### Change one file and push

```swift
let file = try files.download("config/app.plist").first!

try changed(try Data(contentsOf: file.url)).write(to: file.url)

try files.commit(file.path, message: "Change the configuration")
try files.push()
```

### Change several files and commit all that is changed

```swift
try files.download("config")

// ... any of the files of the folder are changed ...

try files.commit(try files.changes(), message: "Change the configuration")
try files.push()
```

### Look at the changes first, and commit only some of them

```swift
let changes = try files.changes()

for change in changes {
    print(change.kind, change.path)
}

let plists = changes.filter { $0.path.hasSuffix(".plist") }

try files.commit(plists, message: "Change the configuration")
```

### Commit only the files that were modified, and leave the new ones out

```swift
let modified = try files.changes().filter { $0.kind == .modified }

try files.commit(modified, message: "Change the configuration")
```

### Find out whether there is anything to commit

```swift
let changes = try files.changes()

if !changes.isEmpty {
    try files.commit(changes, message: "Change the configuration")
    try files.push()
}
```

### Add a new file

Nothing is downloaded for it:

```swift
let url = files.folder.appendingPathComponent("config/new.plist")

try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try data.write(to: url)

try files.commit("config/new.plist", message: "Add a configuration")
try files.push()
```

### Make several commits and push them at once

```swift
try files.commit("config/app.plist", message: "Change the configuration")
try files.commit("version.txt", message: "Change the version")

try files.push()
```

### Pass a word to the hooks of the server with a push

```swift
let options = GitRemoteFilesPushOptions()
options.parameters = ["a-word-for-the-server"]

try files.push(options: options)
```

### Do the change again when the server has refused the push

The server refuses when its branch has got other commits. A new object starts from the branch as it is now:

```swift
func change() throws {
    let files = try GitRemoteFiles(url: url, credentials: credentials)

    try files.open(branch: "main")
    try files.download("config/app.plist")

    // ... the file is changed ...

    try files.commit("config/app.plist", message: "Change the configuration")
    try files.push()
}

do {
    try change()
} catch GitError.remoteFilesError {
    try change()
}
```

### Keep a log of the commands of git

```swift
let files = try GitRemoteFiles(url: url) { progress in
    if case .didRun(let command) = progress {
        log("\(command.commandLine) -> \(command.terminationStatus)")
    }
}
```

### Stop a long download

```swift
DispatchQueue.global().async {
    do {
        try files.download("resources")
    } catch {
        // the download was stopped, or has failed
    }
}

// later, from another thread
files.cancel()
```

## What it is not

`GitRemoteFiles` is not a working copy.

- There is no index, no status of git, no diff and no merge.
- One object has one branch. Another branch is another object.
- A file can be changed or added, not deleted.
- The object does not follow the server: it has the branch as it was when it was opened.

When a program needs any of these, it clones the repository with `GitRepository`.

It needs a server that can leave the content of files out of a clone, as the common hosting services do.
