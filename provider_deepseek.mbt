///|
const DEEPSEEK_DEFAULT_BASE_URL : String = "https://api.deepseek.com"

///|
/// DeepSeek official web search provider (`POST /v1/tools/search`).
pub struct DeepseekProvider {}

///|
pub fn DeepseekProvider::DeepseekProvider() -> DeepseekProvider {
  DeepseekProvider::{ }
}

///|
pub impl SearchProvider for DeepseekProvider with fn name(_self) -> String {
  "deepseek"
}

///|
pub impl SearchProvider for DeepseekProvider with fn tool_name(_self) -> String {
  "deepseek-search"
}

///|
pub impl SearchProvider for DeepseekProvider with fn description(_self) -> String {
  "DeepSeek 联网搜索 (支持 site:/lang:/after:/before: 搜索语法)"
}

///|
pub impl SearchProvider for DeepseekProvider with fn required_params(_self) -> Array[
  String,
] {
  ["deepseek-apiKey"]
}

///|
pub impl SearchProvider for DeepseekProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="count",
      description="返回条数 (1-50)",
      default_value="10",
    ),
    ParamDef::ParamDef(
      name="need_content",
      description="是否在结果中返回网页正文 (true/false)",
      default_value="false",
    ),
    ParamDef::ParamDef(
      name="localization",
      description="用于优先返回本地化搜索结果的 IP 地址",
      default_value="",
    ),
    ParamDef::ParamDef(
      name="ori_question",
      description="触发搜索的用户原始问题 (1-128 字符)",
      default_value="",
    ),
    ParamDef::ParamDef(
      name="baseUrl",
      description="DeepSeek API Base URL",
      default_value=DEEPSEEK_DEFAULT_BASE_URL,
    ),
  ]
}

///|
fn parse_bool_param(raw : String) -> Bool {
  match raw.trim().to_lower() {
    "true" | "1" | "yes" | "on" => true
    _ => false
  }
}

///|
fn clamp_deepseek_count(count : Int32) -> Int32 {
  if count < 1 {
    1
  } else if count > 50 {
    50
  } else {
    count
  }
}

///|
fn deepseek_base_url(params : SearchParams) -> String {
  let raw = params
    .get_provider_param(
      "deepseek",
      "baseUrl",
      default_value=DEEPSEEK_DEFAULT_BASE_URL,
    )
    .unwrap_or(DEEPSEEK_DEFAULT_BASE_URL)
  trim_trailing_slash(raw)
}

///|
pub impl SearchProvider for DeepseekProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("deepseek-apiKey") {
    Some(v) => v
    None => raise MissingParam("deepseek-apiKey")
  }
  let count_raw = params
    .get_provider_param("deepseek", "count", default_value="10")
    .unwrap_or("10")
  let count = clamp_deepseek_count(parse_int_or_default(count_raw, 10))
  let need_content = parse_bool_param(
    params
    .get_provider_param("deepseek", "need_content", default_value="false")
    .unwrap_or("false"),
  )
  let localization = params.get_provider_param("deepseek", "localization")
  let ori_question = params.get_provider_param("deepseek", "ori_question")
  let endpoint = "\{deepseek_base_url(params)}/v1/tools/search"

  ctx.logger.debug("deepseek-search", fields=[
    ("query", Json::string(query)),
    ("count", Json::number(count.to_double())),
    ("need_content", Json::boolean(need_content)),
  ])

  let body_map : Map[String, Json] = Map([
    ("query", Json::string(query)),
    ("count", Json::number(count.to_double())),
    ("need_content", Json::boolean(need_content)),
  ])
  match localization {
    Some(loc) if !loc.is_empty() => body_map["localization"] = Json::string(loc)
    _ => ()
  }
  match ori_question {
    Some(oq) if !oq.is_empty() => body_map["ori_question"] = Json::string(oq)
    _ => ()
  }

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post(
    "deepseek",
    ctx,
    endpoint,
    headers,
    Json::object(body_map),
  )
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(provider="deepseek", status=resp.status, body=resp.body)
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(
        provider="deepseek",
        detail="Invalid JSON response: \{err}",
      )
  }
  let parts : Array[String] = []
  match data {
    Object(root) =>
      match root.get("results") {
        Some(Array(items)) =>
          for i, item in items {
            match item {
              Object(r) => {
                let title = match r.get("title") {
                  Some(String(s)) => s
                  _ => ""
                }
                let url = match r.get("url") {
                  Some(String(s)) => s
                  _ => ""
                }
                let summary = match r.get("summary") {
                  Some(String(s)) => s
                  _ => ""
                }
                let snippet = match r.get("snippet") {
                  Some(String(s)) => s
                  _ => ""
                }
                let content = match r.get("content") {
                  Some(String(s)) => s
                  _ => ""
                }
                let site_name = match r.get("site_name") {
                  Some(String(s)) if !s.is_empty() => Some(s)
                  _ => None
                }
                let date = match r.get("date") {
                  Some(String(s)) if !s.is_empty() => Some(s)
                  _ => None
                }

                let body_text = if need_content && !content.is_empty() {
                  content
                } else if !summary.is_empty() {
                  summary
                } else {
                  snippet
                }

                let meta_parts : Array[String] = []
                match site_name {
                  Some(sn) => meta_parts.push(sn)
                  None => ()
                }
                match date {
                  Some(d) => meta_parts.push(d)
                  None => ()
                }
                let header_line = if meta_parts.is_empty() {
                  "[\{i + 1}] \{title}"
                } else {
                  "[\{i + 1}] \{title} (\{meta_parts.join(" | ")})"
                }
                parts.push("\{header_line}\n\{body_text}\n来源: \{url}")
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

///|
/// Fetches a single URL as clean Markdown via DeepSeek's official Fetch API
/// (`POST /v1/tools/fetch`).
pub async fn deepseek_fetch(
  url : String,
  params : SearchParams,
  ctx~ : SearchContext = SearchContext::SearchContext(),
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("deepseek-apiKey") {
    Some(v) => v
    None => raise MissingParam("deepseek-apiKey")
  }
  let trimmed_url = url.trim().to_owned()
  if trimmed_url.is_empty() {
    return WebSearchResult::WebSearchResult("请输入要抓取的网页 URL")
  }
  if !trimmed_url.has_prefix("http://") && !trimmed_url.has_prefix("https://") {
    raise MissingParam(
      "deepseek-fetch 需要完整的 http:// 或 https:// URL（收到了 '\{trimmed_url}'）；如果要联网搜索关键词请调用 deepseek-search 或 web-search",
    )
  }
  let endpoint = "\{deepseek_base_url(params)}/v1/tools/fetch"
  ctx.logger.debug("deepseek-fetch", fields=[("url", Json::string(trimmed_url))])

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post(
    "deepseek-fetch",
    ctx,
    endpoint,
    headers,
    Json::object(Map([("url", Json::string(trimmed_url))])),
  )
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(
      provider="deepseek-fetch",
      status=resp.status,
      body=resp.body,
    )
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(
        provider="deepseek-fetch",
        detail="Invalid JSON response: \{err}",
      )
  }
  let (title, content) = match data {
    Object(root) => {
      let t = match root.get("title") {
        Some(String(s)) => s
        _ => ""
      }
      let c = match root.get("content") {
        Some(String(s)) => s
        _ => ""
      }
      (t, c)
    }
    _ => ("", "")
  }
  let formatted = if !title.is_empty() && !content.is_empty() {
    "# \{title}\n\n\{content}"
  } else if !content.is_empty() {
    content
  } else if !title.is_empty() {
    title
  } else {
    "未获取到网页内容"
  }
  WebSearchResult::WebSearchResult(formatted)
}
