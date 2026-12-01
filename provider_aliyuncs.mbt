///|
/// Alibaba Cloud MaaS (Qwen) web search provider.
pub struct AliyuncsProvider {}

///|
pub fn AliyuncsProvider::AliyuncsProvider() -> AliyuncsProvider {
  AliyuncsProvider::{ }
}

///|
pub impl SearchProvider for AliyuncsProvider with fn name(_self) -> String {
  "aliyuncs"
}

///|
pub impl SearchProvider for AliyuncsProvider with fn tool_name(_self) -> String {
  "aliyuncs-search"
}

///|
pub impl SearchProvider for AliyuncsProvider with fn description(_self) -> String {
  "阿里云联网搜索 (通义千问)"
}

///|
pub impl SearchProvider for AliyuncsProvider with fn required_params(_self) -> Array[
  String,
] {
  ["aliyuncs-apiKey", "aliyuncs-baseUrl"]
}

///|
pub impl SearchProvider for AliyuncsProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="model",
      description="模型名称",
      default_value="qwen3.7-flash",
    ),
  ]
}

///|
pub impl SearchProvider for AliyuncsProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("aliyuncs-apiKey") {
    Some(v) => v
    None => raise MissingParam("aliyuncs-apiKey")
  }
  let base_url = match params.get("aliyuncs-baseUrl") {
    Some(v) => v
    None => raise MissingParam("aliyuncs-baseUrl")
  }
  let model = params
    .get_provider_param("aliyuncs", "model", default_value="qwen3.7-flash")
    .unwrap_or("qwen3.7-flash")

  ctx.logger.debug("aliyuncs-search", fields=[
    ("query", Json::string(query)),
    ("base_url", Json::string(base_url)),
  ])

  let endpoint = "\{trim_trailing_slash(base_url)}/compatible-mode/v1/responses"
  let req_body = Json::object(
    Map([
      ("model", Json::string(model)),
      ("input", Json::string(query)),
      (
        "tools",
        Json::array([Json::object(Map([("type", Json::string("web_search"))]))]),
      ),
    ]),
  )

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post("aliyuncs", ctx, endpoint, headers, req_body)
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(provider="aliyuncs", status=resp.status, body=resp.body)
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(
        provider="aliyuncs",
        detail="Invalid JSON response: \{err}",
      )
  }
  let text = extract_responses_output_text(data)
  let final_text = if text.is_empty() {
    "未获取到搜索结果"
  } else {
    text
  }
  WebSearchResult::WebSearchResult(final_text)
}
