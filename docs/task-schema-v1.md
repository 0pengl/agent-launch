# AgentLaunch Task Schema v1

AgentLaunch task files are JSON documents. Version 1 is the current stable schema.

```json
{
  "schemaVersion": 1,
  "tasks": [
    {
      "id": "example",
      "kind": "shell_command",
      "config": {}
    }
  ]
}
```

`schemaVersion` is optional for older config files and defaults to `1`. Unsupported versions fail before task execution with:

```json
{
  "status": "failure",
  "exitCode": 2,
  "errorCode": "unsupportedSchemaVersion"
}
```

## Stable Result Shape

The LaunchAgent writes machine-readable results to `<queue-root>/results/<job-id>.json`.

```json
{
  "status": "success",
  "exitCode": 0,
  "standardOutput": "...",
  "standardError": "",
  "errorCode": null
}
```

Agent results also include request metadata:

```json
{
  "id": "job-id",
  "status": "failure",
  "exitCode": 7,
  "errorCode": "processFailed",
  "standardOutput": "...",
  "standardError": "...",
  "startedAt": "2026-06-03T12:00:01Z",
  "finishedAt": "2026-06-03T12:00:03Z"
}
```

## Error Codes

- `configLoadFailed`: the config file could not be read or decoded.
- `invalidConfig`: the selected task is missing required config.
- `processFailed`: a child process exited with a non-zero status, including timeout exit `124`.
- `destinationExists`: the destination file already exists and `overwrite` is false.
- `sourceNotFound`: the configured source path does not exist.
- `destinationNotFound`: the configured destination path does not exist.
- `unsupportedSchemaVersion`: the config file declares an unsupported schema version.
- `unsupportedTaskKind`: the selected task kind is unknown to this runtime.
- `unknownTask`: no task with the requested id exists in the config.
- `unexpectedError`: an operation failed outside the expected validation paths.

## Task Kinds

### `rsync_sync`

Synchronizes one directory to another using `rsync`.

```json
{
  "id": "sync-notes",
  "kind": "rsync_sync",
  "config": {
    "sourceDirectory": "/abs/source/",
    "destinationDirectory": "/abs/destination/",
    "logFilePath": "/abs/logs/sync.log",
    "lockDirectoryPath": "/abs/tmp/sync.lock",
    "rsyncPath": "/usr/bin/rsync",
    "rsyncArguments": ["-a", "--delete", "--itemize-changes"],
    "timeoutSeconds": 300
  }
}
```

Required fields: `sourceDirectory`, `destinationDirectory`, `logFilePath`, `lockDirectoryPath`.

### `shell_command`

Runs a shell command through `shellPath -lc`.

```json
{
  "id": "generate-report",
  "kind": "shell_command",
  "config": {
    "command": "make report",
    "shellPath": "/bin/zsh",
    "logFilePath": "/abs/logs/report.log",
    "lockDirectoryPath": "/abs/tmp/report.lock",
    "timeoutSeconds": 120
  }
}
```

Required field: `command`.

### `copy_file`

Copies a single file and optionally creates parent directories.

```json
{
  "id": "copy-export",
  "kind": "copy_file",
  "config": {
    "sourceFile": "/abs/source/export.json",
    "destinationFile": "/abs/destination/export.json",
    "overwrite": true,
    "createParentDirectories": true
  }
}
```

Required fields: `sourceFile`, `destinationFile`.

### `write_file`

Writes or appends literal text to a file.

```json
{
  "id": "write-marker",
  "kind": "write_file",
  "config": {
    "destinationFile": "/abs/state/last-run.txt",
    "content": "2026-06-04T00:00:00Z\n",
    "append": false,
    "createParentDirectories": true
  }
}
```

Required fields: `destinationFile`, `content`.
