///|
fn resolve_stdio_params(
  params : SearchParams?,
  config : ServerConfig,
  env_vars : Map[String, String],
) -> SearchParams {
  let env_params = create_env_params(registry=config.registry, env_vars~)
  let with_defaults = SearchParams::merge(env_params, config.default_params)
  match params {
    Some(explicit) => SearchParams::merge(with_defaults, explicit)
    None => with_defaults
  }
}

///|
/// Serves the web-search MCP server over any `@io.BinaryReader` / `@io.BinaryWriter`
/// using `unmbt/ciallo-mcp/stdio`'s 3-stage concurrent engine.
/// Useful for deterministic tests (e.g. `@io.memory_pipe()`) and custom transports.
pub async fn serve_io(
  reader : &@io.BinaryReader,
  writer : &@io.BinaryWriter,
  params? : SearchParams,
  config~ : ServerConfig = ServerConfig::ServerConfig(),
  options~ : @mcp_stdio.StdioServerOptions = @mcp_stdio.StdioServerOptions::StdioServerOptions(),
  env? : @runtime.Env,
  env_vars? : Map[String, String],
) -> Unit {
  let resolved_env_vars = match env_vars {
    Some(m) => m
    None => Map([])
  }
  let effective_params = resolve_stdio_params(params, config, resolved_env_vars)
  let server = build_mcp_server(effective_params, config~)
  let resolved_env = match env {
    Some(e) => e
    None => @runtime.Env::Env(vars=resolved_env_vars)
  }
  @mcp_stdio.serve_io(server, reader, writer, options~, env=resolved_env)
}

///|
/// Serves the web-search MCP server over process `stdin`/`stdout` using
/// `unmbt/ciallo-mcp/stdio`. All diagnostic logging goes strictly to `stderr`.
pub async fn serve_stdio(
  params? : SearchParams,
  config~ : ServerConfig = ServerConfig::ServerConfig(),
  options~ : @mcp_stdio.StdioServerOptions = @mcp_stdio.StdioServerOptions::StdioServerOptions(),
  env? : @runtime.Env,
) -> Unit {
  let env_vars = @env.get_env_vars()
  let effective_params = resolve_stdio_params(params, config, env_vars)
  let server = build_mcp_server(effective_params, config~)
  let resolved_env = match env {
    Some(e) => e
    None => @mcp_stdio.env_from_process()
  }
  @mcp_stdio.serve_stdio(server, options~, env=resolved_env)
}
