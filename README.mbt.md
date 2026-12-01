# unmbt/web-search-mcp

基于 [`unmbt/ciallo`](../ciallo)（`unmbt/ciallo-mcp`、`unmbt/ciallo-mcp/stdio`、`unmbt/ciallo-native`、`unmbt/ciallo-js`、`unmbt/ciallo-log`）与 [`unmbt/cac`](../cac) 构建的多引擎 AI 联网搜索 **Model Context Protocol (MCP)** 服务器。

支持 **Streamable HTTP**（`POST /mcp`）与 **Stdio**（`stdio` / `--stdio`）双传输模式，兼容 **MCP `2025-11-25`** 与 **Modern `2026-07-28`**（无状态 `server/discover`、`ttlMs`/`cacheScope` 缓存提示与 `subscriptions/listen`），并可同时编译运行于 **Native 原生二进制** 与 **JavaScript（Node.js 18+ / Bun 1.x）**。

---

## 功能特性

- **多引擎一站接入**：内置 DeepSeek（含 Search + Fetch）、Kimi (Moonshot)、智谱 (Zai)、火山引擎 (豆包)、腾讯云 (混元)、阿里云 (通义千问) 6 家搜索能力。
- **动态按需暴露工具**：只向客户端暴露已配置凭证的搜索引擎；HTTP 模式下支持按单次请求的 URL Query 动态切换密钥和引擎，无需重启服务。
- **通用默认别名**：配置 `default-search=<provider>`（或环境变量 `DEFAULT_SEARCH` / CLI `--default-search`）后，自动额外暴露 `web-search` 通用工具。
- **生产级 Stdio 传输**：复用 `unmbt/ciallo-mcp/stdio` 三段式并发引擎（有界帧解析、并发/排队限流、`ping` 快路径、优雅退出），诊断日志通过 `@ciallo_log.Logger::stderr()` 严格写入 `stderr`，确保 `stdout` 仅输出纯净 JSON-RPC 2.0 帧。
- **双端零胶水运行**：同一套 MoonBit 代码既可编译为无运行时依赖的 Native 可执行文件，也可编译为 ESM JS 产物直接在 Node.js 18+ 或 Bun 1.x 运行（`unmbt/ciallo-js` 自动在 Bun 上走 `Bun.serve`、在 Node.js 上走 `node:http`）。

---

## 环境要求

- **编译 / 开发**：[MoonBit](https://www.moonbitlang.com/) `v1.0.0-rc1+`（`moon 0.1.20261126+`）
- **运行 JS 产物**：Node.js `>= 18` 或 [Bun](https://bun.sh/) `>= 1.1`
- 至少一个搜索引擎的 API Key

---

## 支持的搜索引擎与工具

| 引擎 | Provider 名称 | MCP Tool 名称 | 必填参数 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| **DeepSeek** | `deepseek` | `deepseek-search`、`deepseek-fetch` | `deepseek-apiKey` | DeepSeek 自研搜索（支持 `site:`/`lang:`/`after:`/`before:` 语法）+ 网页抓取转 Markdown |
| **Kimi (Moonshot)** | `kimi` | `kimi-search` | `kimi-apiKey` | 月之暗面 `$web_search` 多轮联网搜索 |
| **智谱 (Zai)** | `zai` | `zai-search` | `zai-apiKey` | 智谱 BigModel 搜索 API，支持多搜索引擎与时间过滤 |
| **火山引擎 (Volces)** | `volces` | `volces-search` | `volces-apiKey` | 豆包大模型联网搜索，支持抖音 / 墨迹 / 头条等附加源 |
| **腾讯云 (Tencentmaas)** | `tencentmaas` | `tencentmaas-search` | `tencentmaas-apiKey` | 混元大模型联网搜索 |
| **阿里云 (Aliyuncs)** | `aliyuncs` | `aliyuncs-search` | `aliyuncs-apiKey` + `aliyuncs-baseUrl` | 通义千问联网搜索（必须同时提供业务空间 URL） |

> 只要配置了 `deepseek-apiKey`（或 `DEEPSEEK_API_KEY`），除 `deepseek-search` 外还会自动暴露 `deepseek-fetch` 工具，接收完整 `http://` 或 `https://` URL 并返回干净的 Markdown 正文。

### 详细参数表

所有参数在 HTTP 模式下通过 URL Query（`{provider}-{param}`）传递，在 Stdio 模式或服务端默认配置下通过环境变量（大写下划线形式）传递。

#### 1. DeepSeek

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `deepseek-apiKey` | `DEEPSEEK_API_KEY` | 是 | — | DeepSeek API Key |
| `deepseek-count` | `DEEPSEEK_COUNT` | 否 | `10` | 返回条数（`1`～`50`） |
| `deepseek-need_content` | `DEEPSEEK_NEED_CONTENT` | 否 | `false` | 是否返回网页正文（`true`/`false`）；为 `false` 时优先返回长摘要 `summary` |
| `deepseek-localization` | `DEEPSEEK_LOCALIZATION` | 否 | `""` | 本地化优先 IP 地址 |
| `deepseek-ori_question` | `DEEPSEEK_ORI_QUESTION` | 否 | `""` | 触发搜索的用户原始问题（1～128 字符） |
| `deepseek-baseUrl` | `DEEPSEEK_BASE_URL` | 否 | `https://api.deepseek.com` | 自定义 DeepSeek API Base URL |

#### 2. Kimi (Moonshot)

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `kimi-apiKey` | `KIMI_API_KEY` | 是 | — | Moonshot API Key |
| `kimi-model` | `KIMI_MODEL` | 否 | `moonshot-v1-32k` | 模型名称 |

#### 3. 智谱 (Zai)

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `zai-apiKey` | `ZAI_API_KEY` | 是 | — | 智谱 API Key |
| `zai-search_engine` | `ZAI_SEARCH_ENGINE` | 否 | `search_std` | 搜索引擎（`search_std` / `search_pro` / `search_pro_sogou` / `search_pro_quark`） |
| `zai-count` | `ZAI_COUNT` | 否 | `10` | 返回结果数（`1`～`50`） |
| `zai-search_recency_filter` | `ZAI_SEARCH_RECENCY_FILTER` | 否 | `noLimit` | 时间过滤（`oneDay` / `oneWeek` / `oneMonth` / `oneYear` / `noLimit`） |
| `zai-content_size` | `ZAI_CONTENT_SIZE` | 否 | `medium` | 内容长度（`medium` / `high`） |

#### 4. 火山引擎 (Volces)

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `volces-apiKey` | `VOLCES_API_KEY` | 是 | — | 火山引擎 Ark API Key |
| `volces-model` | `VOLCES_MODEL` | 否 | `doubao-seed-2-0-mini-260428` | 模型名称 |
| `volces-max_keyword` | `VOLCES_MAX_KEYWORD` | 否 | `2` | 最大关键词数（`1`～`50`） |
| `volces-limit` | `VOLCES_LIMIT` | 否 | `10` | 最大返回结果数（`1`～`50`） |
| `volces-sources` | `VOLCES_SOURCES` | 否 | `""` | 附加搜索源，逗号分隔（如 `douyin,moji,toutiao`） |

#### 5. 腾讯云 (Tencentmaas)

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `tencentmaas-apiKey` | `TENCENTMAAS_API_KEY` | 是 | — | 腾讯云 API Key |
| `tencentmaas-model` | `TENCENTMAAS_MODEL` | 否 | `hy3` | 模型名称 |
| `tencentmaas-search_source` | `TENCENTMAAS_SEARCH_SOURCE` | 否 | `standard` | 搜索版本（`lite` / `standard`） |

#### 6. 阿里云 (Aliyuncs)

| URL Query 参数 | 环境变量 | 必填 | 默认值 | 说明 |
| :--- | :--- | :---: | :--- | :--- |
| `aliyuncs-apiKey` | `ALIYUNCS_API_KEY` | 是 | — | 阿里云 API Key |
| `aliyuncs-baseUrl` | `ALIYUNCS_BASE_URL` | 是 | — | 业务空间 URL（如 `https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com`） |
| `aliyuncs-model` | `ALIYUNCS_MODEL` | 否 | `qwen3.7-flash` | 模型名称 |

#### 7. 默认搜索别名

| URL Query 参数 | 环境变量 | CLI 选项 | 说明 |
| :--- | :--- | :--- | :--- |
| `default-search` | `DEFAULT_SEARCH` | `--default-search <provider>` | 设为任意已配置的 Provider 名称（如 `deepseek`、`kimi`），额外暴露 `web-search` 通用工具 |

> **环境变量兼容规则**：除标准 `UPPER_SNAKE_CASE`（如 `KIMI_API_KEY`）外，还自动兼容紧凑写法（`KIMIAPIKEY`）、原始名（`kimi-apiKey`）以及 `MCP_*` / `WEB_SEARCH_MCP_*` 前缀（如 `MCP_DEEPSEEK_API_KEY`、`WEB_SEARCH_MCP_DEFAULT_SEARCH`）。
>
> **参数覆盖优先级**：HTTP 模式下 `单次请求 URL Query > CLI --default-search > 进程环境变量`；Stdio 模式下 `CLI --default-search > 进程环境变量`。

---

## CLI 命令行参考（`unmbt/cac`）

```text
Usage:
  $ web-search-mcp [stdio|http] [options]

Commands:
  stdio (alias: s)      启动 Stdio MCP 服务器
  http  (alias: serve)  启动 Streamable HTTP MCP 服务器

Options:
  -s, --stdio                  使用 Stdio 传输（等价于 stdio 子命令）
  -t, --transport <mode>       传输模式：http 或 stdio（也可通过 MCP_TRANSPORT 环境变量设置）
  -H, --host <host>            HTTP 监听地址（默认读取 HOST 环境变量，否则 127.0.0.1）
  -p, --port <port>            HTTP 监听端口（默认读取 PORT 环境变量，否则 3000）
  --path <path>                MCP HTTP 端点路径（默认 /mcp）
  --default-search <provider>  指定 web-search 别名对应的默认搜索引擎
  --timeout <ms>               上游搜索 API 超时时间，单位毫秒（默认 60000）
  --max-concurrency <n>        Stdio 模式最大并发处理请求数（默认 16）
  --max-pending <n>            Stdio 模式最大排队请求数，超出返回 -32000（默认 64）
  -v, --verbose                开启 stderr 调试日志（Debug 级别）
  -h, --help                   查看帮助信息
  -V, --version                查看版本号
```

---

## 使用方式一：直接通过 `moon run` 开发运行

```bash
cd web-search-mcp

# 查看帮助
moon run cmd/web-search-mcp -- --help

# 启动 Streamable HTTP 服务（默认 Native 目标，监听 http://127.0.0.1:3000/mcp）
moon run cmd/web-search-mcp

# 自定义监听地址、端口与路径
moon run cmd/web-search-mcp -- http --host 0.0.0.0 --port 8080 --path /mcp

# 启动 Stdio 服务（Bash / macOS / Linux）
DEEPSEEK_API_KEY=YOUR_KEY DEFAULT_SEARCH=deepseek moon run cmd/web-search-mcp -- stdio

# 直接使用 JS 目标运行（无需手动找产物路径）
moon run cmd/web-search-mcp --target js -- http --port 3000
```

PowerShell 下设置环境变量运行 Stdio：

```powershell
$env:DEEPSEEK_API_KEY = "YOUR_KEY"
$env:DEFAULT_SEARCH = "deepseek"
moon run cmd/web-search-mcp -- stdio
```

---

## 使用方式二：编译与运行 Native 原生版

### 1. 编译原生可执行文件

```bash
cd web-search-mcp

# Release 优化编译（推荐用于日常与部署）
moon build cmd/web-search-mcp --target native --release

# 或 Debug 编译
moon build cmd/web-search-mcp --target native
```

编译产物位于：

- `_build/native/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp`

（可将二进制直接复制到任意 `PATH` 目录，例如 `~/.local/bin/web-search-mcp`。）

### 2. 运行原生版

```bash
# HTTP 模式
./web-search-mcp http --host 127.0.0.1 --port 3000 --path /mcp

# Stdio 模式
DEEPSEEK_API_KEY=YOUR_KEY DEFAULT_SEARCH=deepseek ./web-search-mcp stdio
```

---

## 使用方式三：编译与运行 JS 版（Node.js 18+ / Bun 1.x）

`cmd/web-search-mcp/moon.pkg` 已配置 `link.js.format = "esm"`，编译产物是**开箱即用的单文件 ESM 模块**，内部通过 `unmbt/ciallo-js` 与 `unmbt/ciallo-mcp/stdio` 直接桥接 Node.js / Bun 原生 API，无需手写任何胶水代码。

### 1. 编译 JS 版

```bash
cd web-search-mcp

# Release 编译（推荐，代码体积更小）
moon build cmd/web-search-mcp --target js --release

# 或 Debug 编译（带 source map，便于排查问题）
moon build cmd/web-search-mcp --target js
```

编译产物路径：

- **Release**：`_build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js`
- **Debug**：`_build/js/debug/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js`

> **独立拷贝部署注意（ESM 模块识别）**：产物使用 `ESM` 格式（`import` / `export`）。
> - 在 `web-search-mcp` 目录外单独部署时，建议将产物重命名为 **`web-search-mcp.mjs`**，或在同目录放置包含 `{"type": "module"}` 的 `package.json`，这样 Node.js 不会报 `SyntaxError: Cannot use import statement outside a module`。
> - Bun 原生直接支持运行 `.js` ESM 文件。

```bash
# 示例：导出为独立可分发的 .mjs 文件
cp _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js ./dist/web-search-mcp.mjs
```

### 2. 用 Node.js 18+ 运行 JS 版

```bash
# 查看帮助
node ./dist/web-search-mcp.mjs --help

# 启动 Streamable HTTP 服务（底层自动动态加载 node:http）
node ./dist/web-search-mcp.mjs http --host 127.0.0.1 --port 3000 --path /mcp

# 启动 Stdio 服务（Bash / macOS / Linux）
DEEPSEEK_API_KEY=YOUR_KEY DEFAULT_SEARCH=deepseek node ./dist/web-search-mcp.mjs stdio
```

Windows PowerShell 示例：

```powershell
# HTTP 模式
node _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js http --port 3000

# Stdio 模式
$env:DEEPSEEK_API_KEY = "YOUR_KEY"
$env:DEFAULT_SEARCH = "deepseek"
node _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js --stdio
```

### 3. 用 Bun 1.x 运行 JS 版

在 Bun 运行时下，`unmbt/ciallo-js` 会自动检测并使用原生 `Bun.serve`，无需任何额外参数：

```bash
# HTTP 模式
bun run _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js http --port 3000

# Stdio 模式
DEEPSEEK_API_KEY=YOUR_KEY DEFAULT_SEARCH=deepseek bun run _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js stdio
```

如果希望用 Bun 将 JS 产物进一步打成单文件可执行程序，也可以执行：

```bash
bun build --compile _build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js --outfile dist/web-search-mcp-bun
```

---

## Streamable HTTP 接口调试示例

服务启动后暴露以下端点：

- `GET /health`：健康检查，返回服务名称、版本、MCP 路径与支持的引擎列表
- `POST /mcp`（或 `--path` 指定路径）：MCP Streamable HTTP JSON-RPC 2.0 端点
- `OPTIONS /mcp`：CORS 预检响应（`204 No Content`）
- `GET /mcp`：返回 `405 Method Not Allowed`（引导使用 POST Streamable HTTP）

### 1. 健康检查

```bash
curl http://127.0.0.1:3000/health
```

### 2. 服务发现（MCP `2026-07-28` Modern）

```bash
curl -X POST "http://127.0.0.1:3000/mcp?deepseek-apiKey=YOUR_KEY&default-search=deepseek" \
  -H "Content-Type: application/json" \
  -H "MCP-Protocol-Version: 2026-07-28" \
  -d '{
    "jsonrpc": "2.0",
    "id": 1,
    "method": "server/discover",
    "params": {
      "_meta": {
        "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        "io.modelcontextprotocol/clientCapabilities": {}
      }
    }
  }'
```

### 3. 获取工具列表（`tools/list`）

```bash
curl -X POST "http://127.0.0.1:3000/mcp?deepseek-apiKey=YOUR_KEY&kimi-apiKey=KIMI_KEY&default-search=deepseek" \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
```

上述请求会动态返回：`kimi-search`、`deepseek-search`、`web-search`（默认委托给 `deepseek`）以及 `deepseek-fetch`。

### 4. 调用联网搜索（`tools/call`）

```bash
curl -X POST "http://127.0.0.1:3000/mcp?deepseek-apiKey=YOUR_KEY&deepseek-count=5&default-search=deepseek" \
  -H "Content-Type: application/json" \
  -d '{
    "jsonrpc": "2.0",
    "id": 3,
    "method": "tools/call",
    "params": {
      "name": "web-search",
      "arguments": {
        "query": "MoonBit site:moonbitlang.com"
      }
    }
  }'
```

### 5. 调用 DeepSeek 网页抓取（`deepseek-fetch`）

```bash
curl -X POST "http://127.0.0.1:3000/mcp?deepseek-apiKey=YOUR_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "jsonrpc": "2.0",
    "id": 4,
    "method": "tools/call",
    "params": {
      "name": "deepseek-fetch",
      "arguments": {
        "url": "https://api-docs.deepseek.com/zh-cn/guides/search/"
      }
    }
  }'
```

---

## 在 MCP 客户端中接入

### 1. Streamable HTTP 模式（MCP Inspector / Cursor / Claude Desktop）

先启动 HTTP 服务（Native 版或 JS 版均可），然后在客户端配置 URL（按需拼接一个或多个引擎参数）：

```json
{
  "mcpServers": {
    "web-search": {
      "url": "http://127.0.0.1:3000/mcp?deepseek-apiKey=YOUR_KEY&default-search=deepseek"
    }
  }
}
```

> 在 **MCP Inspector** 中连接时，协议版本选择 **Modern (`2026-07-28`)** 或 **Legacy (`2025-11-25`)** 均可正常工作；请确保 URL 中带了至少一个引擎的 API Key 参数（或服务端进程环境中已配置对应环境变量），否则 `tools/list` 为空。

### 2. Stdio 模式 — 使用 Native 二进制

```json
{
  "mcpServers": {
    "web-search": {
      "command": "D:/project/moonbit/unmbt/web-search-mcp/_build/native/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.exe",
      "args": ["stdio"],
      "env": {
        "DEEPSEEK_API_KEY": "YOUR_KEY",
        "DEEPSEEK_COUNT": "10",
        "DEFAULT_SEARCH": "deepseek"
      }
    }
  }
}
```

### 3. Stdio 模式 — 使用 JS 版（Node.js）

```json
{
  "mcpServers": {
    "web-search": {
      "command": "node",
      "args": [
        "D:/path/to/web-search-mcp.mjs",
        "stdio"
      ],
      "env": {
        "DEEPSEEK_API_KEY": "YOUR_KEY",
        "KIMI_API_KEY": "YOUR_KIMI_KEY",
        "DEFAULT_SEARCH": "deepseek"
      }
    }
  }
}
```

### 4. Stdio 模式 — 使用 JS 版（Bun）

```json
{
  "mcpServers": {
    "web-search": {
      "command": "bun",
      "args": [
        "run",
        "D:/project/moonbit/unmbt/web-search-mcp/_build/js/release/build/unmbt/web-search-mcp/cmd/web-search-mcp/web-search-mcp.js",
        "stdio"
      ],
      "env": {
        "DEEPSEEK_API_KEY": "YOUR_KEY",
        "DEFAULT_SEARCH": "deepseek"
      }
    }
  }
}
```

---

## 作为 MoonBit 库使用与扩展

### 基础用法（可测示例）

```mbt check
///|
test "build MCP server with env params" {
  let params = @wsm.create_env_params(
    env_vars=Map([("KIMI_API_KEY", "sk-demo"), ("DEFAULT_SEARCH", "kimi")]),
  )
  let registry = @wsm.ProviderRegistry::default()
  assert_eq(registry.available_providers(params).map(p => p.tool_name()), [
    "kimi-search",
  ])
  assert_eq(
    registry.default_search_provider(params).map(p => p.name()),
    Some("kimi"),
  )
}
```

### 自定义搜索引擎 Provider

实现 `SearchProvider` trait 并注册到 `ProviderRegistry` 即可在 HTTP 和 Stdio 模式中自动生效：

```mbt nocheck
///|
pub struct CustomProvider {}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn name(_self) -> String {
  "custom"
}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn tool_name(_self) -> String {
  "custom-search"
}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn description(_self) -> String {
  "自定义搜索引擎"
}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn required_params(_self) -> Array[
  String,
] {
  ["custom-apiKey"]
}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn optional_params(_self) -> Array[
  @wsm.ParamDef,
] {
  []
}

///|
pub impl @wsm.SearchProvider for CustomProvider with fn search(
  _self,
  query,
  params,
  _ctx,
) -> @wsm.WebSearchResult raise @wsm.SearchError {
  let _key = params.get("custom-apiKey")
  @wsm.WebSearchResult::WebSearchResult("自定义搜索结果: \{query}")
}
```

---

## 开发与测试

```bash
# 类型检查（零警告）
moon check . cmd/web-search-mcp --target native --deny-warn
moon check . cmd/web-search-mcp --target js --deny-warn

# 运行全部测试（含 README.mbt.md 中的 mbt check 用例）
moon test . cmd/web-search-mcp --target native
moon test . cmd/web-search-mcp --target js
```
