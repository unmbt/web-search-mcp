///|
pub let server_name : String = "web-search-mcp"

///|
pub let server_version : String = "0.1.0"

///|
pub let default_host : String = "127.0.0.1"

///|
pub let default_port : Int32 = 3000

///|
pub let default_path : String = "/mcp"

///|
pub let default_timeout_ms : Int32 = 60000

///|
/// Errors raised during provider registration or web search execution.
#derive(Eq, @debug.Debug)
pub(all) suberror SearchError {
  MissingParam(String)
  ToolNotFound(String)
  DuplicateProvider(String)
  ApiError(provider~ : String, status~ : Int32, body~ : String)
  ParseError(provider~ : String, detail~ : String)
  NetworkError(provider~ : String, detail~ : String)
}

///|
pub impl Show for SearchError with fn output(self, logger) {
  match self {
    MissingParam(msg) => logger.write_string("Missing parameter: \{msg}")
    ToolNotFound(msg) => logger.write_string(msg)
    DuplicateProvider(name) =>
      logger.write_string("Provider '\{name}' is already registered")
    ApiError(provider~, status~, body~) =>
      logger.write_string("\{provider} API error: \{status} \{body}")
    ParseError(provider~, detail~) =>
      logger.write_string("\{provider}: \{detail}")
    NetworkError(provider~, detail~) =>
      logger.write_string("\{provider} network error: \{detail}")
  }
}

///|
/// Optional provider parameter metadata.
#derive(Eq, @debug.Debug)
pub(all) struct ParamDef {
  name : String
  description : String
  default_value : String?
}

///|
pub fn ParamDef::ParamDef(
  name~ : String,
  description~ : String,
  default_value? : String,
) -> ParamDef {
  { name, description, default_value, }
}

///|
/// Normalized text result returned by a search provider.
#derive(Eq, @debug.Debug)
pub(all) struct WebSearchResult {
  text : String
}

///|
pub fn WebSearchResult::WebSearchResult(text : String) -> WebSearchResult {
  { text, }
}

///|
pub fn WebSearchResult::to_call_tool_result(
  self : WebSearchResult,
) -> @ciallo_mcp.CallToolResult {
  @ciallo_mcp.CallToolResult::text(self.text)
}

///|
/// Minimal HTTP response structure returned by `HttpPostFn`.
#derive(Eq, @debug.Debug)
pub(all) struct HttpResponse {
  status : Int32
  body : String
}

///|
pub fn HttpResponse::HttpResponse(
  status~ : Int32,
  body~ : String,
) -> HttpResponse {
  { status, body, }
}

///|
/// Pluggable async HTTP JSON POST transport used by providers.
/// Defaults to `default_http_post` (backed by `moonbitlang/core/async/http`)
/// and can be replaced in tests or custom environments.
pub type HttpPostFn = async (String, Map[String, String], @json.Json, Int32) -> HttpResponse raise SearchError

///|
/// Execution context passed to each `SearchProvider::search` invocation.
pub(all) struct SearchContext {
  http_post : HttpPostFn
  timeout_ms : Int32
  logger : @ciallo_log.Logger
}

///|
pub fn SearchContext::SearchContext(
  http_post~ : HttpPostFn = default_http_post,
  timeout_ms~ : Int32 = default_timeout_ms,
  logger~ : @ciallo_log.Logger = @ciallo_log.Logger::stderr(),
) -> SearchContext {
  { http_post, timeout_ms, logger, }
}

///|
/// Search provider trait. Implement this trait and register with `ProviderRegistry`
/// to expose a new search engine as an MCP tool.
pub(open) trait SearchProvider {
  fn name(Self) -> String
  fn tool_name(Self) -> String
  fn description(Self) -> String
  fn required_params(Self) -> Array[String]
  fn optional_params(Self) -> Array[ParamDef]
  async fn search(Self, String, SearchParams, SearchContext) -> WebSearchResult raise SearchError
}

///|
/// Standard MCP `inputSchema` shared by all search tools.
pub fn search_tool_input_schema() -> @json.Json {
  Json::object(
    Map([
      ("type", Json::string("object")),
      (
        "properties",
        Json::object(
          Map([
            (
              "query",
              Json::object(
                Map([
                  ("type", Json::string("string")),
                  ("description", Json::string("搜索内容")),
                ]),
              ),
            ),
          ]),
        ),
      ),
      ("required", Json::array([Json::string("query")])),
    ]),
  )
}
