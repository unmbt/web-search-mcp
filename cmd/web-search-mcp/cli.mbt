///|
#derive(Eq, @debug.Debug)
pub(all) enum TransportMode {
  Http
  Stdio
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CliOptions {
  transport : TransportMode
  host : String
  port : Int32
  path : String
  default_search : String?
  timeout_ms : Int32
  max_concurrency : Int32
  max_pending : Int32
  verbose : Bool
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum CliAction {
  ShowText(String)
  Run(CliOptions)
}

///|
#derive(Eq, @debug.Debug)
pub(all) suberror CliError {
  InvalidTransport(String)
  InvalidPort(String)
}

///|
pub impl Show for CliError with fn output(self, logger) {
  match self {
    InvalidTransport(mode) =>
      logger.write_string(
        "Invalid transport '\{mode}': expected 'http' or 'stdio'",
      )
    InvalidPort(raw) =>
      logger.write_string("Invalid port '\{raw}': expected integer 1..65535")
  }
}

///|
/// Builds the declarative `unmbt/cac` CLI definition for `web-search-mcp`.
pub fn build_cli() -> @cac.CAC {
  let cli = @cac.new(name=@wsm.server_name)
  cli
  .usage("[stdio|http] [options]")
  .option(
    "-s, --stdio",
    "Run MCP server over stdio transport",
    option_type=@cac.OptionType::Bool,
  )
  .option(
    "-t, --transport <mode>",
    "Transport mode: http or stdio (or MCP_TRANSPORT env)",
    option_type=@cac.OptionType::String,
  )
  .option(
    "-H, --host <host>",
    "HTTP bind host (default: HOST env or 127.0.0.1)",
    option_type=@cac.OptionType::String,
  )
  .option(
    "-p, --port <port>",
    "HTTP listen port (default: PORT env or 3000)",
    option_type=@cac.OptionType::Number,
  )
  .option(
    "--path <path>",
    "MCP Streamable HTTP endpoint path",
    default=Json::string(@wsm.default_path),
    option_type=@cac.OptionType::String,
  )
  .option(
    "--default-search <provider>",
    "Default search provider for web-search alias (kimi/zai/volces/tencentmaas/aliyuncs/deepseek)",
    option_type=@cac.OptionType::String,
  )
  .option(
    "--timeout <ms>",
    "Upstream search API timeout in milliseconds",
    default=Json::number(@wsm.default_timeout_ms.to_double()),
    option_type=@cac.OptionType::Number,
  )
  .option(
    "--max-concurrency <n>",
    "Max concurrent stdio JSON-RPC requests",
    default=Json::number(16.0),
    option_type=@cac.OptionType::Number,
  )
  .option(
    "--max-pending <n>",
    "Max pending stdio JSON-RPC requests before overload",
    default=Json::number(64.0),
    option_type=@cac.OptionType::Number,
  )
  .option(
    "-v, --verbose",
    "Enable verbose debug logging to stderr",
    option_type=@cac.OptionType::Bool,
  )
  .example("web-search-mcp --port 3000")
  .example("web-search-mcp http --host 0.0.0.0 --port 8080 --path /mcp")
  .example("web-search-mcp --stdio")
  .example("web-search-mcp stdio --default-search kimi")
  |> ignore

  cli
  .command("stdio", description="Start MCP server over stdio transport")
  .alias_name("s")
  |> ignore

  cli
  .command(
    "http",
    description="Start MCP server over Streamable HTTP transport",
  )
  .alias_name("serve")
  |> ignore

  cli.help().version(@wsm.server_version, custom_flags="-V, --version")
}

///|
fn normalize_endpoint_path(raw : String) -> String {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    @wsm.default_path
  } else if trimmed.has_prefix("/") {
    trimmed
  } else {
    "/\{trimmed}"
  }
}

///|
fn resolve_transport(
  ctx : @cac.Context,
  env_vars : Map[String, String],
) -> TransportMode raise CliError {
  match ctx.command_name {
    "stdio" => return TransportMode::Stdio
    "http" => return TransportMode::Http
    _ => ()
  }
  if ctx.bool("stdio") {
    return TransportMode::Stdio
  }
  match ctx.string("transport") {
    Some(raw) => {
      let mode = raw.trim().to_lower()
      if mode == "stdio" {
        return TransportMode::Stdio
      } else if mode == "http" {
        return TransportMode::Http
      } else {
        raise InvalidTransport(raw)
      }
    }
    None => ()
  }
  match env_vars.get("MCP_TRANSPORT") {
    Some(raw) => {
      let mode = raw.trim().to_lower()
      if mode == "stdio" {
        return TransportMode::Stdio
      } else if mode == "http" || mode.is_empty() {
        return TransportMode::Http
      } else {
        raise InvalidTransport(raw)
      }
    }
    None => TransportMode::Http
  }
}

///|
fn resolve_port(
  ctx : @cac.Context,
  env_vars : Map[String, String],
) -> Int32 raise CliError {
  match ctx.int("port") {
    Some(p) => if p >= 1 && p <= 65535 { p } else { raise InvalidPort("\{p}") }
    None =>
      match env_vars.get("PORT") {
        Some(raw) => {
          let trimmed = raw.trim().to_owned()
          if trimmed.is_empty() {
            @wsm.default_port
          } else {
            let p = @string.parse_int(trimmed) catch {
              _ => raise InvalidPort(trimmed)
            }
            if p >= 1 && p <= 65535 {
              p
            } else {
              raise InvalidPort(trimmed)
            }
          }
        }
        None => @wsm.default_port
      }
  }
}

///|
fn resolve_host(ctx : @cac.Context, env_vars : Map[String, String]) -> String {
  match ctx.string("host") {
    Some(h) if !h.trim().is_empty() => h.trim().to_owned()
    _ =>
      match env_vars.get("HOST") {
        Some(h) if !h.trim().is_empty() => h.trim().to_owned()
        _ => @wsm.default_host
      }
  }
}

///|
/// Parses CLI arguments and environment defaults into a structured `CliAction`.
pub fn parse_cli(
  argv? : Array[String],
  env_vars~ : Map[String, String] = @env.get_env_vars(),
) -> CliAction raise {
  let cli = build_cli()
  match cli.parse(argv?, run=false) {
    Help(text) | Version(text) => CliAction::ShowText(text)
    Matched(ctx) => {
      let transport = resolve_transport(ctx, env_vars)
      let host = resolve_host(ctx, env_vars)
      let port = resolve_port(ctx, env_vars)
      let path = normalize_endpoint_path(
        ctx.string("path").unwrap_or(@wsm.default_path),
      )
      let default_search = match ctx.string("defaultSearch") {
        Some(v) if !v.trim().is_empty() => Some(v.trim().to_owned())
        _ =>
          match ctx.string("default-search") {
            Some(v) if !v.trim().is_empty() => Some(v.trim().to_owned())
            _ => None
          }
      }
      let timeout_ms = match ctx.int("timeout") {
        Some(v) if v > 0 => v
        _ => @wsm.default_timeout_ms
      }
      let max_concurrency = match ctx.int("maxConcurrency") {
        Some(v) if v > 0 => v
        _ =>
          match ctx.int("max-concurrency") {
            Some(v) if v > 0 => v
            _ => 16
          }
      }
      let max_pending = match ctx.int("maxPending") {
        Some(v) if v > 0 => v
        _ =>
          match ctx.int("max-pending") {
            Some(v) if v > 0 => v
            _ => 64
          }
      }
      let verbose = ctx.bool("verbose")
      CliAction::Run({
        transport,
        host,
        port,
        path,
        default_search,
        timeout_ms,
        max_concurrency,
        max_pending,
        verbose,
      })
    }
  }
}
