///|
/// Zhipu AI (BigModel / Zai) web search provider.
pub struct ZaiProvider {}

///|
pub fn ZaiProvider::ZaiProvider() -> ZaiProvider {
  ZaiProvider::{ }
}

///|
pub impl SearchProvider for ZaiProvider with fn name(_self) -> String {
  "zai"
}

///|
pub impl SearchProvider for ZaiProvider with fn tool_name(_self) -> String {
  "zai-search"
}

///|
pub impl SearchProvider for ZaiProvider with fn description(_self) -> String {
  "智谱 AI 联网搜索"
}

///|
pub impl SearchProvider for ZaiProvider with fn required_params(_self) -> Array[
  String,
] {
  ["zai-apiKey"]
}

///|
pub impl SearchProvider for ZaiProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="search_engine",
      description="搜索引擎 (search_std/search_pro/search_pro_sogou/search_pro_quark)",
      default_value="search_std",
    ),
    ParamDef::ParamDef(
      name="count",
      description="返回结果数 (1-50)",
      default_value="10",
    ),
    ParamDef::ParamDef(
      name="search_recency_filter",
      description="时间过滤 (oneDay/oneWeek/oneMonth/oneYear/noLimit)",
      default_value="noLimit",
    ),
    ParamDef::ParamDef(
      name="content_size",
      description="内容长度 (medium/high)",
      default_value="medium",
    ),
  ]
}

///|
pub impl SearchProvider for ZaiProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("zai-apiKey") {
    Some(v) => v
    None => raise MissingParam("zai-apiKey")
  }
  let search_engine = params
    .get_provider_param("zai", "search_engine", default_value="search_std")
    .unwrap_or("search_std")
  let count_str = params
    .get_provider_param("zai", "count", default_value="10")
    .unwrap_or("10")
  let count = parse_int_or_default(count_str, 10)
  let recency_filter = params
    .get_provider_param("zai", "search_recency_filter", default_value="noLimit")
    .unwrap_or("noLimit")
  let content_size = params.get_provider_param(
    "zai",
    "content_size",
    default_value="medium",
  )

  ctx.logger.debug("zai-search", fields=[
    ("query", Json::string(query)),
    ("engine", Json::string(search_engine)),
  ])

  let body_map : Map[String, Json] = Map([
    ("search_query", Json::string(query)),
    ("search_engine", Json::string(search_engine)),
    ("search_intent", Json::boolean(false)),
    ("count", Json::number(count.to_double())),
    ("search_recency_filter", Json::string(recency_filter)),
  ])
  match content_size {
    Some(cs) if !cs.is_empty() => body_map["content_size"] = Json::string(cs)
    _ => ()
  }

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post(
    "zai",
    ctx,
    "https://open.bigmodel.cn/api/paas/v4/web_search",
    headers,
    Json::object(body_map),
  )
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(provider="zai", status=resp.status, body=resp.body)
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(provider="zai", detail="Invalid JSON response: \{err}")
  }
  let parts : Array[String] = []
  match data {
    Object(root) =>
      match root.get("search_result") {
        Some(Array(items)) =>
          for i, item in items {
            match item {
              Object(r) => {
                let title = match r.get("title") {
                  Some(String(s)) => s
                  _ => ""
                }
                let content = match r.get("content") {
                  Some(String(s)) => s
                  _ => ""
                }
                let link = match r.get("link") {
                  Some(String(s)) => s
                  _ => ""
                }
                parts.push("[\{i + 1}] \{title}\n\{content}\n来源: \{link}")
              }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  let text = parts.join("\n\n")
  let final_text = if text.is_empty() { "未找到搜索结果" } else { text }
  WebSearchResult::WebSearchResult(final_text)
}
