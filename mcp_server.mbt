///|
/// Shared configuration for building MCP servers, HTTP apps, and Stdio runners.
pub(all) struct ServerConfig {
  server_name : String
  server_version : String
  path : String
  timeout_ms : Int32
  default_params : SearchParams
  registry : ProviderRegistry
  logger : @ciallo_log.Logger
  http_post : HttpPostFn
  instructions : String?
}

///|
pub fn ServerConfig::ServerConfig(
  server_name~ : String = server_name,
  server_version~ : String = server_version,
  path~ : String = default_path,
  timeout_ms~ : Int32 = default_timeout_ms,
  default_params~ : SearchParams = SearchParams::SearchParams(),
  registry~ : ProviderRegistry = ProviderRegistry::default(),
  logger~ : @ciallo_log.Logger = @ciallo_log.Logger::stderr(),
  http_post~ : HttpPostFn = default_http_post,
  instructions? : String,
) -> ServerConfig {
  {
    server_name,
    server_version,
    path,
    timeout_ms,
    default_params,
    registry,
    logger,
    http_post,
    instructions,
  }
}

///|
fn extract_query_arg(args : Map[String, @json.Json]) -> String {
  match args.get("query") {
    Some(String(s)) => s.trim().to_owned()
    _ => ""
  }
}

///|
fn make_search_tool_handler(
  provider : &SearchProvider,
  params : SearchParams,
  search_ctx : SearchContext,
) -> async (Map[String, @json.Json], @ciallo_mcp.McpRequestContext) -> @ciallo_mcp.CallToolResult {
  async fn(args, req_ctx) {
    let query = extract_query_arg(args)
    if query.is_empty() {
      return @ciallo_mcp.CallToolResult::text("请输入搜索关键词")
    }
    req_ctx.send_log(
      @ciallo_mcp.McpLogLevel::Debug,
      Json::object(
        Map([
          ("provider", Json::string(provider.name())),
          ("query", Json::string(query)),
        ]),
      ),
      logger="web-search-mcp",
    )
    let result = provider.search(query, params, search_ctx) catch {
      err => {
        search_ctx.logger.error("search provider failed", fields=[
          ("provider", Json::string(provider.name())),
          ("error", Json::string("\{err}")),
        ])
        return @ciallo_mcp.CallToolResult::text("\{err}", is_error=true)
      }
    }
    result.to_call_tool_result()
  }
}

///|
/// Builds a configured `@ciallo_mcp.McpServer` exposing only the providers
/// whose required parameters are present in `params`, plus the optional
/// `web-search` alias when `default-search` points to an available provider.
pub fn build_mcp_server(
  params : SearchParams,
  config~ : ServerConfig = ServerConfig::ServerConfig(),
) -> @ciallo_mcp.McpServer {
  let info = @ciallo_mcp.McpImplementation::McpImplementation(
    name=config.server_name,
    version=config.server_version,
    description="Multi-provider AI web search MCP server",
  )
  let server = @ciallo_mcp.McpServer::McpServer(
    info~,
    instructions?=config.instructions,
  )
  ignore(server.enable_logging())

  let search_ctx = SearchContext::SearchContext(
    http_post=config.http_post,
    timeout_ms=config.timeout_ms,
    logger=config.logger,
  )
  let schema = search_tool_input_schema()
  let annotations = @ciallo_mcp.ToolAnnotations::ToolAnnotations(
    read_only_hint=true,
    destructive_hint=false,
    idempotent_hint=false,
    open_world_hint=true,
  )

  for provider in config.registry.available_providers(params) {
    ignore(
      server.register_tool(
        name=provider.tool_name(),
        description=provider.description(),
        input_schema=schema,
        annotations~,
        handler=make_search_tool_handler(provider, params, search_ctx),
      ),
    )
  }

  match config.registry.default_search_provider(params) {
    Some(target) =>
      ignore(
        server.register_tool(
          name="web-search",
          description="网络搜索 (默认使用 \{target.name()})",
          input_schema=schema,
          annotations~,
          handler=make_search_tool_handler(target, params, search_ctx),
        ),
      )
    None => ()
  }

  // When DeepSeek API key is configured, also expose `deepseek-fetch` (`POST /v1/tools/fetch`)
  if params.has("deepseek-apiKey") {
    let fetch_schema = Json::object(
      Map([
        ("type", Json::string("object")),
        (
          "properties",
          Json::object(
            Map([
              (
                "url",
                Json::object(
                  Map([
                    ("type", Json::string("string")),
                    (
                      "description",
                      Json::string("要抓取的网页 HTTP/HTTPS URL"),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        ("required", Json::array([Json::string("url")])),
      ]),
    )
    ignore(
      server.register_tool(
        name="deepseek-fetch",
        description="DeepSeek 网页抓取，将单个网页转换为干净的 Markdown 文本",
        input_schema=fetch_schema,
        annotations~,
        handler=async fn(args, req_ctx) {
          let target_url = match args.get("url") {
            Some(String(s)) => s.trim().to_owned()
            _ => ""
          }
          if target_url.is_empty() {
            return @ciallo_mcp.CallToolResult::text(
              "请输入要抓取的网页 URL",
            )
          }
          req_ctx.send_log(
            @ciallo_mcp.McpLogLevel::Debug,
            Json::object(
              Map([
                ("provider", Json::string("deepseek-fetch")),
                ("url", Json::string(target_url)),
              ]),
            ),
            logger="web-search-mcp",
          )
          let result = deepseek_fetch(target_url, params, ctx=search_ctx) catch {
            err => {
              search_ctx.logger.error("deepseek-fetch failed", fields=[
                ("error", Json::string("\{err}")),
              ])
              return @ciallo_mcp.CallToolResult::text("\{err}", is_error=true)
            }
          }
          result.to_call_tool_result()
        },
      ),
    )
  }

  server
}
