# AgentLaunch

[English](#english) | [中文](#中文)

---

<a id="english"></a>

## English

**AgentLaunch** is a macOS local automation runtime for AI coding agents. It lets an agent submit structured tasks through a workspace-scoped request queue, while a user-authorized macOS `LaunchAgent` executes those tasks locally and writes structured results back to the workspace.

The public project name is AgentLaunch. The installed agent binary currently remains `CodexHelperAgent` for compatibility.

It is designed for developers who want AI agents such as Codex-like coding assistants to perform reliable local automation without giving the agent uncontrolled access to the whole system.

> AgentLaunch is not a sandbox escape tool. It does not patch, hook, inject into, or modify Codex or any other agent process. It relies on explicit user installation and macOS permission controls.

---

## Why AgentLaunch?

AI coding agents are good at planning and editing code, but local automation often fails because of macOS permissions, inherited sandbox restrictions, unstable working directories, iCloud paths, external storage, application access, logging, locking, and timeout handling.

AgentLaunch separates these concerns:

```text
AI Agent
  ↓ writes request JSON inside an allowed workspace
Workspace Queue
  ↓ watched by user LaunchAgent
CodexHelperAgent
  ↓ executes a configured task
TaskRunner
  ↓ writes structured result JSON
Workspace Queue
```

The agent only needs to read and write files in the workspace queue. The local execution is performed by a user-level `LaunchAgent` that the user installs and authorizes.

---

## Key Features

- macOS-first local automation runtime.
- Pure command-line agent binary; no SwiftUI, AppKit, or `NSApplication` startup.
- User-level `LaunchAgent` mode.
- Workspace-scoped request/result queue.
- JSON-based task configuration.
- Stable task invocation protocol: `--task <task-id> --config <config-path>`.
- Structured result JSON for machine consumption.
- Schema versioning.
- Stable error codes.
- Task timeout support.
- Per-project queues, logs, locks, and temporary directories.
- Multiple task kinds:
	- `rsync_sync`
	- `shell_command`
	- `copy_file`
	- `write_file`

---

## Security Model

AgentLaunch is built around explicit user authorization, workspace scoping, and auditable task execution.

### What AgentLaunch does

- Executes only tasks that are declared in a user-provided `tasks.json` configuration file.
- Uses request files and result files as the communication protocol.
- Lets each project maintain its own queue, configuration, logs, locks, and temporary files.
- Allows users to decide which queue roots the `LaunchAgent` listens to.
- Lets users grant or withhold macOS permissions such as Full Disk Access.

### What AgentLaunch does not do

AgentLaunch does **not**:

- Modify Codex or any other agent runtime.
- Disable sandbox checks in another application.
- Inject code into another process.
- Patch binaries.
- Use private APIs to bypass macOS security controls.
- Automatically grant itself system permissions.
- Provide a remote shell server.
- Run as root by default.

### Trust boundary

AgentLaunch assumes that:

1. The user controls which `LaunchAgent` is installed.
2. The user controls which queue roots are registered.
3. The user controls the contents of `tasks.json`.
4. The agent can only submit task requests through workspace-writable queue files.

If an agent can write arbitrary requests to a registered queue, it can ask AgentLaunch to execute any task that is already configured in that queue's `tasks.json`. Therefore, task configuration should be treated as a security boundary.

### Recommended hardening

For public or shared use, prefer the following practices:

- Keep each project in its own queue root.
- Do not share writable `tasks.json` files across unrelated projects.
- Use absolute paths in task configuration.
- Scope file read/write tasks to the intended workspace whenever possible.
- Avoid broad `shell_command` tasks unless they call a reviewed script.
- Keep API keys, tokens, cookies, SSH keys, and credentials out of the repository.
- Store secrets in environment variables, macOS Keychain, or private configuration files that are not committed.
- Review tasks before granting Full Disk Access.
- Add human approval around destructive actions such as deletion, overwrite, network upload, `git push`, package publishing, and credential access.
- Keep logs, results, and failed request files out of public repositories.

---

## macOS Permissions

AgentLaunch uses normal macOS user-level permissions.

Depending on your tasks, macOS may require the user to grant access manually in:

```text
System Settings
  → Privacy & Security
  → Full Disk Access
```

Full Disk Access is optional and should be granted only when your configured tasks genuinely need access outside the project workspace.

If your automation only reads and writes files inside a project workspace, you should configure paths so that AgentLaunch does not need broad disk access.

---

## Non-goals

AgentLaunch is not intended to be:

- A general-purpose GUI application.
- A long-running scheduler for arbitrary background jobs.
- A replacement for MCP.
- A remote administration tool.
- A privilege escalation tool.
- A sandbox escape tool.
- A project-specific script wrapper.

---

## Current Status

AgentLaunch has implemented the core goals from v1, v1.1, v1.2, and v2:

- **v1**: Configuration-driven task execution and pure command-line agent startup.
- **v1.1**: LaunchAgent request/result file queue, machine-consumable result JSON, `status`, `standardOutput`, `standardError`, and `exitCode` fields.
- **v1.2**: Added `shell_command` to validate that the helper is not only an `rsync` wrapper.
- **v2**: Added `copy_file` and `write_file`, explicit schema v1, stable error codes, timeouts, and examples.

Future changes should remain backward-compatible with schema v1. If compatibility must be broken, introduce a new `schemaVersion` instead of silently changing v1 behavior.

---

## Task Schema

Task configuration uses JSON schema v1. Older configurations may omit `schemaVersion`; the runtime treats missing versions as `1`. New configurations should set it explicitly:

```json
{
  "schemaVersion": 1,
  "tasks": [
    {
      "id": "run-local-command",
      "kind": "shell_command",
      "config": {
        "command": "printf hello",
        "timeoutSeconds": 30
      }
    }
  ]
}
```

See:

- [`docs/task-schema-v1.md`](docs/task-schema-v1.md)
- [`examples/tasks.schema-v1.json`](examples/tasks.schema-v1.json)

---

## Usage
AgentLaunch runs through a user-authorized macOS background agent. It no longer supports direct `CodexHelper --task ...` execution because automation runners often cannot reliably execute local binaries directly.

The AI agent writes request files and reads result files. The actual task execution is performed by `CodexHelperAgent`, started by the user-level LaunchAgent.

### Install

```bash
./script/install_launch_agent.sh
```

Default installation path:

```text
~/Library/Application Support/CodexHelper/
  bin/
    CodexHelperAgent
  tasks.json
  logs/
  tmp/
  codex-helper-version.txt
```

Default queue path:

```text
~/Library/Application Support/CodexHelper/
  requests/
  processing/
  results/
  failed/
```

Default LaunchAgent plist:

```text
~/Library/LaunchAgents/io.github.0pengl.AgentLaunch.plist
```

### Workspace queue mode

If the AI agent runner can only write inside a project workspace, place the queue under that workspace:

```bash
CODEX_HELPER_QUEUE_ROOT="/Users/you/Projects/MyProject/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

For multiple project queues:

```bash
CODEX_HELPER_QUEUE_ROOTS="/Users/you/Projects/ProjectA/.codex-helper-queue:/Users/you/Projects/ProjectB/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

`CODEX_HELPER_QUEUE_ROOTS` is written into the LaunchAgent plist during installation. When adding, removing, or changing queue roots, run `script/install_launch_agent.sh` again to rewrite and reload the service.

Recommended project structure:

```text
project-root/
  .codex-helper-queue/
    requests/
    processing/
    results/
    failed/
  automation/
    codex-helper/
      tasks.json
      logs/
      tmp/
    run.sh
```

---

## Writing Requests

Write a request as a temporary file first, then atomically rename it to `.json`. This prevents `CodexHelperAgent` from reading a partially written file.

Example:

```bash
PROJECT_ROOT="/Users/you/Projects/MyProject"
QUEUE_ROOT="$PROJECT_ROOT/.codex-helper-queue"
CONFIG="$PROJECT_ROOT/automation/codex-helper/tasks.json"
TASK_ID="run-local-script"
JOB_ID="$TASK_ID-$(date +%Y%m%d-%H%M%S)-$$"
TMP_FILE="$QUEUE_ROOT/requests/$JOB_ID.tmp"
REQUEST_FILE="$QUEUE_ROOT/requests/$JOB_ID.json"

mkdir -p \
  "$QUEUE_ROOT/requests" \
  "$QUEUE_ROOT/processing" \
  "$QUEUE_ROOT/results" \
  "$QUEUE_ROOT/failed"

cat >"$TMP_FILE" <<JSON
{
  "id": "$JOB_ID",
  "task": "$TASK_ID",
  "config": "$CONFIG",
  "createdAt": "$(date -Iseconds)"
}
JSON

mv "$TMP_FILE" "$REQUEST_FILE"
```

In multi-project mode, the request's `config` field should point to that project's own `tasks.json`, not a shared empty configuration file.

---

## Reading Results

Results are written to:

```text
<queue-root>/results/<job-id>.json
```

Example result:

```json
{
  "id": "run-local-script-20260603-120000",
  "status": "success",
  "exitCode": 0,
  "errorCode": null,
  "standardOutput": "...",
  "standardError": "...",
  "startedAt": "2026-06-03T12:00:01Z",
  "finishedAt": "2026-06-03T12:00:03Z"
}
```

When `exitCode == 0`, `status` is `success`; otherwise it is `failure`. If a request JSON cannot be parsed or misses required fields, it is moved to `failed/`.

---

## Verify LaunchAgent

Check service status:

```bash
launchctl print gui/$(id -u)/io.github.0pengl.AgentLaunch
```

Verify that `CodexHelperAgent` remains a pure CLI binary:

```bash
otool -L "$HOME/Library/Application Support/CodexHelper/bin/CodexHelperAgent" | grep -E 'AppKit|SwiftUI'
```

Expected output: no lines.

---

## Uninstall

```bash
./script/uninstall_launch_agent.sh
```

By default, uninstalling removes the LaunchAgent plist and stops the service, but does not delete data under:

```text
~/Library/Application Support/CodexHelper
```

To remove local data as well:

```bash
./script/uninstall_launch_agent.sh --remove-data
```

---

## Example `tasks.json`

```json
{
  "schemaVersion": 1,
  "tasks": [
    {
      "id": "sync-folder",
      "kind": "rsync_sync",
      "config": {
        "sourceDirectory": "/path/source/",
        "destinationDirectory": "/path/dest/",
        "logFilePath": "/path/logs/sync.log",
        "lockDirectoryPath": "/path/tmp/sync.lock",
        "rsyncPath": "/usr/bin/rsync",
        "rsyncArguments": [
          "-a",
          "--itemize-changes"
        ],
        "timeoutSeconds": 300
      }
    },
    {
      "id": "run-local-script",
      "kind": "shell_command",
      "config": {
        "command": "/path/to/script.sh --flag",
        "shellPath": "/bin/zsh",
        "logFilePath": "/path/logs/script.log",
        "lockDirectoryPath": "/path/tmp/script.lock",
        "timeoutSeconds": 120
      }
    },
    {
      "id": "copy-export",
      "kind": "copy_file",
      "config": {
        "sourceFile": "/path/source/export.json",
        "destinationFile": "/path/state/export.json",
        "overwrite": true
      }
    },
    {
      "id": "write-marker",
      "kind": "write_file",
      "config": {
        "destinationFile": "/path/state/last-run.txt",
        "content": "completed\n"
      }
    }
  ]
}
```

`rsync_sync` remains compatible with older flat-field configurations, but new configurations should place task-specific fields under the `config` object.

---

## Troubleshooting

### The agent cannot write to the default queue

Some AI agent runners can only write inside the workspace. Use a workspace queue:

```bash
CODEX_HELPER_QUEUE_ROOT="/abs/path/to/project/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

### `Unknown task id in config`

The request probably points to the wrong `tasks.json`. In multi-project mode, each request should point to the project-specific configuration file:

```text
/abs/path/to/project/automation/codex-helper/tasks.json
```

### External runner returns code `-1`

This usually means the failure happened in the runner or sandbox execution layer, not inside the task logic. Check:

- Whether the runner is allowed to execute a Mach-O binary.
- Whether the path is visible to the runner.
- Whether the binary has executable permissions.
- Whether macOS extended attributes are blocking execution.
- Whether the runner has timeout, output truncation, or process allowlist restrictions.

If you want to avoid inherited runner restrictions, use LaunchAgent mode and submit a request through the queue.

### Old binary crashes before writing logs

Older versions that used SwiftUI/AppKit entry points could initialize `NSApplication` before task parsing and logging. Rebuild and reinstall the current pure command-line agent binary.

---

## Packaging for Automation

Generate a runtime package for external automation:

```bash
./script/package_for_automation.sh /abs/path/to/automation-folder
```

The script builds `CodexHelperAgent`, copies it to the target automation folder, sets executable permissions, removes execution-blocking extended attributes when possible, and writes `codex-helper-version.txt`.

Copying a package is optional. In most cases, prefer the shared helper installation and per-project queue roots.

---

## Responsible Use

AgentLaunch gives local automation capabilities to AI agents. Use it carefully.

Do not configure tasks that expose secrets, delete important files, upload private data, publish packages, or modify production systems unless you have added appropriate review and approval controls.

---

## License

AgentLaunch is released under the MIT License. See [`LICENSE`](LICENSE).

---

<a id="中文"></a>

# 中文

## AgentLaunch 是什么

**AgentLaunch** 是一个面向 macOS 的本地自动化运行时，用于让 AI 编程 Agent 通过工作区内的结构化任务队列提交请求，再由用户授权安装的 macOS `LaunchAgent` 在本机执行任务，并把结构化结果写回工作区。

公开项目名称是 AgentLaunch。为保持兼容，当前安装的 agent 二进制仍暂时保留为 `CodexHelperAgent`。

它适合希望让 Codex 类编程 Agent 执行更稳定本地自动化任务的开发者，同时避免把整个系统权限直接暴露给 Agent。

> AgentLaunch 不是沙盒逃逸工具。它不会修改、Hook、注入或 Patch Codex，也不会修改任何 Agent 进程。它依赖用户显式安装、显式授权，以及 macOS 自身权限控制机制。

---

## 为什么需要 AgentLaunch

AI 编程 Agent 擅长规划和修改代码，但在执行本地自动化任务时，常常会遇到 macOS 权限、继承型沙盒限制、工作目录不稳定、iCloud 路径、外部存储、App 访问、日志、锁、超时等问题。

AgentLaunch 将这些问题拆开处理：

```text
AI Agent
  ↓ 在允许访问的 workspace 内写入 request JSON
Workspace Queue
  ↓ 被用户级 LaunchAgent 监听
CodexHelperAgent
  ↓ 执行已配置任务
TaskRunner
  ↓ 写入结构化 result JSON
Workspace Queue
```

Agent 只需要读写工作区内的队列文件；真正的本地执行由用户安装并授权的 `LaunchAgent` 完成。

---

## 核心特性

- macOS 优先的本地自动化运行时。
- 纯命令行 agent 二进制，不初始化 SwiftUI、AppKit 或 `NSApplication`。
- 支持用户级 `LaunchAgent` 模式。
- 支持工作区范围内的 request/result 文件队列。
- 使用 JSON 进行任务配置。
- 稳定调用协议：`--task <task-id> --config <config-path>`。
- 支持机器可消费的结构化 result JSON。
- 支持 schema version。
- 支持稳定错误码。
- 支持任务超时。
- 支持每个项目独立维护 queue、日志、锁和临时目录。
- 支持多种 task kind：
	- `rsync_sync`
	- `shell_command`
	- `copy_file`
	- `write_file`

---

## 安全模型

AgentLaunch 的安全模型基于三个原则：用户显式授权、工作区范围隔离、可审计任务执行。

### AgentLaunch 会做什么

- 只执行用户在 `tasks.json` 中声明的任务。
- 使用 request 文件和 result 文件作为通信协议。
- 允许每个项目维护自己的 queue、配置、日志、锁和临时目录。
- 由用户决定 `LaunchAgent` 监听哪些 queue root。
- 由用户决定是否授予 Full Disk Access 等 macOS 权限。

### AgentLaunch 不会做什么

AgentLaunch 不会：

- 修改 Codex 或任何其他 Agent runtime。
- 关闭其他应用的沙盒检查。
- 向其他进程注入代码。
- Patch 二进制文件。
- 使用私有 API 绕过 macOS 安全控制。
- 自动给自己授予系统权限。
- 提供远程 Shell 服务。
- 默认以 root 运行。

### 信任边界

AgentLaunch 假设：

1. 用户控制安装哪个 `LaunchAgent`。
2. 用户控制注册哪些 queue root。
3. 用户控制 `tasks.json` 的内容。
4. Agent 只能通过工作区可写的 queue 文件提交任务请求。

如果某个 Agent 能向已注册 queue 写入任意 request，它就可以请求执行该 queue 对应 `tasks.json` 中已经配置好的任务。因此，`tasks.json` 本身应被视为安全边界。

### 建议的安全加固方式

公开发布或多人使用时，建议：

- 每个项目使用独立 queue root。
- 不要让无关项目共享同一个可写 `tasks.json`。
- 任务配置中尽量使用绝对路径。
- 文件读写任务尽量限制在目标 workspace 内。
- 谨慎使用过宽泛的 `shell_command`，优先调用经过审查的脚本。
- 不要把 API key、token、cookie、SSH key、凭据等提交到仓库。
- 敏感信息应通过环境变量、macOS Keychain 或不会提交的私有配置文件提供。
- 授予 Full Disk Access 前，应先检查任务配置。
- 对删除、覆盖、网络上传、`git push`、包发布、凭据访问等高风险动作增加人工确认。
- 不要把 logs、results、failed request 文件提交到公开仓库。

---

## macOS 权限说明

AgentLaunch 使用普通 macOS 用户级权限。

根据任务内容，macOS 可能要求用户手动授权：

```text
系统设置
  → 隐私与安全性
  → 完全磁盘访问权限
```

Full Disk Access 不是必需权限。只有当任务确实需要访问项目工作区之外的数据时，才建议授予。

如果自动化只读写项目工作区内文件，应通过路径配置让 AgentLaunch 不需要广泛磁盘权限。

---

## 非目标

AgentLaunch 当前不以这些方向为目标：

- 不是通用 GUI 应用。
- 不是任意后台任务调度器。
- 不是 MCP 替代品。
- 不是远程管理工具。
- 不是提权工具。
- 不是沙盒逃逸工具。
- 不是只服务某个仓库的专用脚本壳。

---

## 当前状态

当前实现已经落地 v1、v1.1、v1.2 和 v2 的核心目标：

- **v1**：配置驱动的任务执行和纯命令行 agent 启动。
- **v1.1**：LaunchAgent request/result 文件队列、机器可消费 result JSON、`status`、`standardOutput`、`standardError`、`exitCode` 字段。
- **v1.2**：增加 `shell_command`，验证 helper 不只是 `rsync` 封装器。
- **v2**：增加 `copy_file` 和 `write_file`，明确 schema v1、错误码、timeout 和 examples。

后续扩展应保持 schema v1 向后兼容；需要破坏兼容时，应增加新的 `schemaVersion`，不要静默改变 v1 语义。

---

## 任务 Schema

任务配置使用 JSON schema v1。旧配置可以省略 `schemaVersion`，runtime 会按 `1` 处理；新配置建议显式写：

```json
{
  "schemaVersion": 1,
  "tasks": [
    {
      "id": "run-local-command",
      "kind": "shell_command",
      "config": {
        "command": "printf hello",
        "timeoutSeconds": 30
      }
    }
  ]
}
```

完整字段说明见：

- [`docs/task-schema-v1.md`](docs/task-schema-v1.md)
- [`examples/tasks.schema-v1.json`](examples/tasks.schema-v1.json)

---

## 用法
AgentLaunch 通过用户授权的 macOS 后台 Agent 执行任务。由于自动化 runner 往往无法稳定地直接执行本机二进制，项目不再支持直接 `CodexHelper --task ...` 执行。

AI Agent 只写 request 文件、读取 result 文件；真正执行任务的是用户级 LaunchAgent 启动的 `CodexHelperAgent`。

### 安装

```bash
./script/install_launch_agent.sh
```

默认安装到：

```text
~/Library/Application Support/CodexHelper/
  bin/
    CodexHelperAgent
  tasks.json
  logs/
  tmp/
  codex-helper-version.txt
```

默认队列目录：

```text
~/Library/Application Support/CodexHelper/
  requests/
  processing/
  results/
  failed/
```

默认 plist：

```text
~/Library/LaunchAgents/io.github.0pengl.AgentLaunch.plist
```

### 工作区队列模式

如果 AI Agent runner 只能写入项目工作区，可以把 queue 放在项目目录下：

```bash
CODEX_HELPER_QUEUE_ROOT="/Users/you/Projects/MyProject/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

多个项目队列：

```bash
CODEX_HELPER_QUEUE_ROOTS="/Users/you/Projects/ProjectA/.codex-helper-queue:/Users/you/Projects/ProjectB/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

`CODEX_HELPER_QUEUE_ROOTS` 是安装 LaunchAgent 时写入 plist 的配置。新增、移除或修改 queue root 后，需要重新运行 `script/install_launch_agent.sh`，以便重写并重新加载服务。

推荐目录结构：

```text
project-root/
  .codex-helper-queue/
    requests/
    processing/
    results/
    failed/
  automation/
    codex-helper/
      tasks.json
      logs/
      tmp/
    run.sh
```

---

## 写入 Request

自动化应先把 request 写为临时文件，然后原子性 rename 为 `.json`，避免 `CodexHelperAgent` 读取到半写入文件。

示例：

```bash
PROJECT_ROOT="/Users/you/Projects/MyProject"
QUEUE_ROOT="$PROJECT_ROOT/.codex-helper-queue"
CONFIG="$PROJECT_ROOT/automation/codex-helper/tasks.json"
TASK_ID="run-local-script"
JOB_ID="$TASK_ID-$(date +%Y%m%d-%H%M%S)-$$"
TMP_FILE="$QUEUE_ROOT/requests/$JOB_ID.tmp"
REQUEST_FILE="$QUEUE_ROOT/requests/$JOB_ID.json"

mkdir -p \
  "$QUEUE_ROOT/requests" \
  "$QUEUE_ROOT/processing" \
  "$QUEUE_ROOT/results" \
  "$QUEUE_ROOT/failed"

cat >"$TMP_FILE" <<JSON
{
  "id": "$JOB_ID",
  "task": "$TASK_ID",
  "config": "$CONFIG",
  "createdAt": "$(date -Iseconds)"
}
JSON

mv "$TMP_FILE" "$REQUEST_FILE"
```

多项目模式下，request 的 `config` 字段应指向该项目自己的 `tasks.json`，不要指向共享安装目录中的空配置。

---

## 读取 Result

结果写入：

```text
<queue-root>/results/<job-id>.json
```

示例：

```json
{
  "id": "run-local-script-20260603-120000",
  "status": "success",
  "exitCode": 0,
  "errorCode": null,
  "standardOutput": "...",
  "standardError": "...",
  "startedAt": "2026-06-03T12:00:01Z",
  "finishedAt": "2026-06-03T12:00:03Z"
}
```

`exitCode == 0` 时 `status` 为 `success`，否则为 `failure`。request JSON 无法解析或缺少必填字段时，会被移动到 `failed/`。

---

## 验证 LaunchAgent

检查服务状态：

```bash
launchctl print gui/$(id -u)/io.github.0pengl.AgentLaunch
```

检查 `CodexHelperAgent` 是否仍是纯 CLI：

```bash
otool -L "$HOME/Library/Application Support/CodexHelper/bin/CodexHelperAgent" | grep -E 'AppKit|SwiftUI'
```

预期没有输出。

---

## 卸载

```bash
./script/uninstall_launch_agent.sh
```

默认只移除 LaunchAgent plist 并停止服务，不删除以下目录中的数据：

```text
~/Library/Application Support/CodexHelper
```

如果需要连本地数据一起删除：

```bash
./script/uninstall_launch_agent.sh --remove-data
```

---

## `tasks.json` 示例

```json
{
  "schemaVersion": 1,
  "tasks": [
    {
      "id": "sync-folder",
      "kind": "rsync_sync",
      "config": {
        "sourceDirectory": "/path/source/",
        "destinationDirectory": "/path/dest/",
        "logFilePath": "/path/logs/sync.log",
        "lockDirectoryPath": "/path/tmp/sync.lock",
        "rsyncPath": "/usr/bin/rsync",
        "rsyncArguments": [
          "-a",
          "--itemize-changes"
        ],
        "timeoutSeconds": 300
      }
    },
    {
      "id": "run-local-script",
      "kind": "shell_command",
      "config": {
        "command": "/path/to/script.sh --flag",
        "shellPath": "/bin/zsh",
        "logFilePath": "/path/logs/script.log",
        "lockDirectoryPath": "/path/tmp/script.lock",
        "timeoutSeconds": 120
      }
    },
    {
      "id": "copy-export",
      "kind": "copy_file",
      "config": {
        "sourceFile": "/path/source/export.json",
        "destinationFile": "/path/state/export.json",
        "overwrite": true
      }
    },
    {
      "id": "write-marker",
      "kind": "write_file",
      "config": {
        "destinationFile": "/path/state/last-run.txt",
        "content": "completed\n"
      }
    }
  ]
}
```

`rsync_sync` 兼容早期扁平字段写法，但新配置建议统一放在 `config` 对象里。

---

## 故障排查

### Agent 无法写入默认 queue

某些 AI Agent runner 只能写入工作区。此时应使用 workspace queue：

```bash
CODEX_HELPER_QUEUE_ROOT="/abs/path/to/project/.codex-helper-queue" \
  ./script/install_launch_agent.sh
```

### 返回 `Unknown task id in config`

通常是 request 指向了错误的 `tasks.json`。多项目模式下，每个 request 都应指向项目自己的配置：

```text
/abs/path/to/project/automation/codex-helper/tasks.json
```

### 外部 runner 返回 code `-1`

这通常表示失败发生在 runner 或沙盒执行层，而不是任务逻辑内部。请检查：

- runner 是否允许执行 Mach-O 二进制。
- runner 可见路径是否与本机路径一致。
- 二进制是否有可执行权限。
- 文件是否带有阻止执行的扩展属性。
- runner 是否存在超时、输出截断或进程白名单限制。

如果要避免继承 runner 的限制，建议使用 LaunchAgent 模式，通过 queue 提交 request。

### 旧二进制在写日志前崩溃

旧版本曾使用 SwiftUI/AppKit app 入口，可能在任务解析和日志初始化前初始化 `NSApplication`。请重新构建并安装当前纯命令行 agent 二进制。

---

## 自动化运行包

生成给外部自动化使用的运行包：

```bash
./script/package_for_automation.sh /abs/path/to/automation-folder
```

脚本会构建 `CodexHelperAgent`，复制到目标自动化目录，设置可执行权限，尽可能清理影响执行的扩展属性，并写入 `codex-helper-version.txt`。

复制运行包是可选方式。多数情况下，更推荐使用共享 helper 安装目录和每个项目自己的 queue root。

---

## 负责任使用

AgentLaunch 会把本地自动化能力交给 AI Agent 使用，应谨慎配置。

除非已经加入适当的审核和确认机制，否则不要配置会暴露密钥、删除重要文件、上传私有数据、发布软件包或修改生产系统的任务。

---

## License

AgentLaunch 使用 MIT License 发布。见 [`LICENSE`](LICENSE)。
