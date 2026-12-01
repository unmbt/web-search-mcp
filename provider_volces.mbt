///|
/// Volcengine Ark (Doubao) web search provider.
pub struct VolcesProvider {}

///|
pub fn VolcesProvider::VolcesProvider() -> VolcesProvider {
  VolcesProvider::{ }
}

///|
pub impl SearchProvider for VolcesProvider with fn name(_self) -> String {
  "volces"
}

///|
pub impl SearchProvider for VolcesProvider with fn tool_name(_self) -> String {
  "volces-search"
}

///|
pub impl SearchProvider for VolcesProvider with fn description(_self) -> String {
  "火山引擎联网搜索 (豆包)"
}

///|
pub impl SearchProvider for VolcesProvider with fn required_params(_self) -> Array[
  String,
] {
  ["volces-apiKey"]
}

///|
pub impl SearchProvider for VolcesProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="model",
      description="模型名称",
      default_value="doubao-seed-2-0-mini-260428",
    ),
    ParamDef::ParamDef(
      name="max_keyword",
      description="最大关键词数 (1-50)",
      default_value="2",
    ),
    ParamDef::ParamDef(
      name="limit",
      description="最大返回结果数 (1-50)",
      default_value="10",
    ),
    ParamDef::ParamDef(
      name="sources",
      description="附加搜索源 (逗号分隔: douyin,moji,toutiao)",
      default_value="",
    ),
  ]
}

///|
fn extract_responses_output_text(data : Json) -> String {
  let text_parts : Array[String] = []
  match data {
    Object(root) =>
      match root.get("output") {
        Some(Array(outputs)) =>
          for output in outputs {
            match output {
              Object(out_obj) =>
                if out_obj.get("type") == Some(Json::string("message")) {
                  match out_obj.get("content") {
                    Some(Array(contents)) =>
                      for c in contents {
                        match c {
                          Object(c_obj) =>
                            if c_obj.get("type") ==
                              Some(Json::string("output_text")) {
                              match c_obj.get("text") {
                                Some(String(t)) if !t.is_empty() =>
                                  text_parts.push(t)
                                _ => ()
                              }
                            }
                          _ => ()
                        }
                      }
                    _ => ()
                  }
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  text_parts.join("\n")
}

///|
pub impl SearchProvider for VolcesProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("volces-apiKey") {
    Some(v) => v
    None => raise MissingParam("volces-apiKey")
  }
  let model = params
    .get_provider_param(
      "volces",
      "model",
      default_value="doubao-seed-2-0-mini-260428",
    )
    .unwrap_or("doubao-seed-2-0-mini-260428")
  let max_keyword = parse_int_or_default(
    params
    .get_provider_param("volces", "max_keyword", default_value="2")
    .unwrap_or("2"),
    2,
  )
  let limit = parse_int_or_default(
    params
    .get_provider_param("volces", "limit", default_value="10")
    .unwrap_or("10"),
    10,
  )
  let sources_str = params
    .get_provider_param("volces", "sources", default_value="")
    .unwrap_or("")

  ctx.logger.debug("volces-search", fields=[
    ("query", Json::string(query)),
    ("model", Json::string(model)),
  ])

  let tool_map : Map[String, Json] = Map([
    ("type", Json::string("web_search")),
    ("max_keyword", Json::number(max_keyword.to_double())),
    ("limit", Json::number(limit.to_double())),
  ])
  if !sources_str.is_empty() {
    let sources_arr : Array[Json] = []
    for part in sources_str.split(",") {
      let trimmed = part.trim().to_owned()
      if !trimmed.is_empty() {
        sources_arr.push(Json::string(trimmed))
      }
    }
    if !sources_arr.is_empty() {
      tool_map["sources"] = Json::array(sources_arr)
    }
  }

  let req_body = Json::object(
    Map([
      ("model", Json::string(model)),
      ("stream", Json::boolean(false)),
      ("tools", Json::array([Json::object(tool_map)])),
      (
        "input",
        Json::array([
          Json::object(
            Map([
              ("role", Json::string("user")),
              (
                "content",
                Json::array([
                  Json::object(
                    Map([
                      ("type", Json::string("input_text")),
                      ("text", Json::string(query)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    ]),
  )

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])
  let resp = provider_http_post(
    "volces", ctx, "https://ark.cn-beijing.volces.com/api/v3/responses", headers,
    req_body,
  )
  if resp.status < 200 || resp.status >= 300 {
    raise ApiError(provider="volces", status=resp.status, body=resp.body)
  }

  let data = @json.parse(resp.body) catch {
    err =>
      raise ParseError(
        provider="volces",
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
