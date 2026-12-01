///|
/// Tencent Cloud MaaS (Hunyuan) web search provider.
pub struct TencentmaasProvider {}

///|
pub fn TencentmaasProvider::TencentmaasProvider() -> TencentmaasProvider {
  TencentmaasProvider::{ }
}

///|
pub impl SearchProvider for TencentmaasProvider with fn name(_self) -> String {
  "tencentmaas"
}

///|
pub impl SearchProvider for TencentmaasProvider with fn tool_name(_self) -> String {
  "tencentmaas-search"
}

///|
pub impl SearchProvider for TencentmaasProvider with fn description(_self) -> String {
  "腾讯云联网搜索 (混元)"
}

///|
pub impl SearchProvider for TencentmaasProvider with fn required_params(_self) -> Array[
  String,
] {
  ["tencentmaas-apiKey"]
}

///|
pub impl SearchProvider for TencentmaasProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="model",
      description="模型名称",
      default_value="hy3",
    ),
    ParamDef::ParamDef(
      name="search_source",
      description="搜索版本 (lite/standard)",
      default_value="standard",
    ),
  ]
}

///|
pub impl SearchProvider for TencentmaasProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("tencentmaas-apiKey") {
    Some(v) => v
    None => raise MissingParam("tencentmaas-apiKey")
  }
  let model = params
    .get_provider_param("tencentmaas", "model", default_value="hy3")
    .unwrap_or("hy3")
  let search_source = params
    .get_provider_param(
      "tencentmaas",
      "search_source",
      default_value="standard",
    )
    .unwrap_or("standard")

  ctx.logger.debug("tencentmaas-search", fields=[
    ("query", Json::string(query)),
    ("model", Json::string(model)),
  ])

  let req_body = Json::object(
    Map([
      ("model", Json::string(model)),
      (
        "messages",
        Json::array([
          Json::object(
            Map([
              ("role", Json::string("system")),
              ("content", Json::string("You are a helpful assistant.")),
            ]),
          ),
          Json::object(
            Map([
              ("role", Json::string("user")),
              ("content", Json::string(query)),
            ]),
          ),
        ]),
      ),
      (
        "web_search_options",
        Json::object(
          Map([
            ("enable", Json::boolean(true)),
            ("search_source", Json::string(search_source)),
          ]),
        ),
      ),
      ("stream", Json::boolean(false)),
    ]),
  )

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post(
    "tencentmaas", ctx, "https://tokenhub.tencentmaas.com/v1/chat/completions", headers,
    req_body,
  )
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(provider="tencentmaas", status=resp.status, body=resp.body)
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(
        provider="tencentmaas",
        detail="Invalid JSON response: \{err}",
      )
  }
  let text = match data {
    Object(root) =>
      match root.get("choices") {
        Some(Array(choices)) if !choices.is_empty() =>
          match choices[0] {
            Object(c) =>
              match c.get("message") {
                Some(Object(m)) =>
                  match m.get("content") {
                    Some(String(s)) => s
                    _ => ""
                  }
                _ => ""
              }
            _ => ""
          }
        _ => ""
      }
    _ => ""
  }
  let final_text = if text.is_empty() {
    "未获取到搜索结果"
  } else {
    text
  }
  WebSearchResult::WebSearchResult(final_text)
}
