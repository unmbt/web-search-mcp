///|
/// Kimi AI (Moonshot) web search provider using `$web_search` builtin_function.
pub struct KimiProvider {}

///|
pub fn KimiProvider::KimiProvider() -> KimiProvider {
  KimiProvider::{ }
}

///|
pub impl SearchProvider for KimiProvider with fn name(_self) -> String {
  "kimi"
}

///|
pub impl SearchProvider for KimiProvider with fn tool_name(_self) -> String {
  "kimi-search"
}

///|
pub impl SearchProvider for KimiProvider with fn description(_self) -> String {
  "Kimi AI 联网搜索 (Moonshot)"
}

///|
pub impl SearchProvider for KimiProvider with fn required_params(_self) -> Array[
  String,
] {
  ["kimi-apiKey"]
}

///|
pub impl SearchProvider for KimiProvider with fn optional_params(_self) -> Array[
  ParamDef,
] {
  [
    ParamDef::ParamDef(
      name="model",
      description="模型名称",
      default_value="moonshot-v1-32k",
    ),
  ]
}

///|
pub impl SearchProvider for KimiProvider with fn search(
  _self,
  query,
  params,
  ctx,
) -> WebSearchResult raise SearchError {
  let api_key = match params.get("kimi-apiKey") {
    Some(v) => v
    None => raise MissingParam("kimi-apiKey")
  }
  let model = params
    .get_provider_param("kimi", "model", default_value="moonshot-v1-32k")
    .unwrap_or("moonshot-v1-32k")
  ctx.logger.debug("kimi-search", fields=[
    ("query", Json::string(query)),
    ("model", Json::string(model)),
  ])

  let messages : Array[Json] = [
    Json::object(
      Map([
        ("role", Json::string("system")),
        (
          "content",
          Json::string(
            "你是 Kimi，由 Moonshot AI 提供的人工智能助手，你更擅长中文和英文的对话。你会为用户提供安全，有帮助，准确的回答。同时，你会拒绝一切涉及恐怖主义，种族歧视，黄色暴力等问题的回答。Moonshot AI 为专有名词，不可翻译成其他语言。",
          ),
        ),
      ]),
    ),
    Json::object(
      Map([("role", Json::string("user")), ("content", Json::string(query))]),
    ),
  ]

  let tools : Json = Json::array([
    Json::object(
      Map([
        ("type", Json::string("builtin_function")),
        ("function", Json::object(Map([("name", Json::string("$web_search"))]))),
      ]),
    ),
  ])

  let headers : Map[String, String] = Map([
    ("Authorization", "Bearer \{api_key}"),
    ("Content-Type", "application/json"),
  ])

  let mut finish_reason : String? = None
  let mut result_text = ""
  let mut turns : Int32 = 0
  let max_turns : Int32 = 10

  while (finish_reason is None || finish_reason == Some("tool_calls")) &&
        turns < max_turns {
    turns = turns + 1
    let req_body = Json::object(
      Map([
        ("model", Json::string(model)),
        ("messages", Json::array(messages.copy())),
        ("tools", tools),
        ("stream", Json::boolean(false)),
      ]),
    )
    let resp = provider_http_post(
      "kimi", ctx, "https://api.moonshot.cn/v1/chat/completions", headers, req_body,
    )
    if resp.status < 200 || resp.status >= 300 {
      raise ApiError(provider="kimi", status=resp.status, body=resp.body)
    }
    let data = @json.parse(resp.body) catch {
      err =>
        raise ParseError(
          provider="kimi",
          detail="Invalid JSON response: \{err}",
        )
    }
    let choice = match data {
      Object(root) =>
        match root.get("choices") {
          Some(Array(choices)) if !choices.is_empty() =>
            match choices[0] {
              Object(c) => c
              _ =>
                raise ParseError(
                  provider="kimi",
                  detail="Invalid choice object returned from API",
                )
            }
          _ =>
            raise ParseError(
              provider="kimi",
              detail="No choice returned from API",
            )
        }
      _ =>
        raise ParseError(
          provider="kimi",
          detail="Expected JSON object response from API",
        )
    }
    let reason = match choice.get("finish_reason") {
      Some(String(s)) => s
      _ => ""
    }
    finish_reason = Some(reason)
    let msg_json = choice.get("message")
    if reason == "tool_calls" {
      match msg_json {
        Some(Object(msg_obj) as raw_msg) => {
          messages.push(raw_msg)
          match msg_obj.get("tool_calls") {
            Some(Array(tool_calls)) =>
              for tc in tool_calls {
                match tc {
                  Object(tc_obj) => {
                    let call_id = match tc_obj.get("id") {
                      Some(String(s)) => s
                      _ => ""
                    }
                    let (fn_name, raw_args) = match tc_obj.get("function") {
                      Some(Object(fn_obj)) => {
                        let fname = match fn_obj.get("name") {
                          Some(String(s)) => s
                          _ => ""
                        }
                        let fargs = match fn_obj.get("arguments") {
                          Some(String(s)) => s
                          _ => "{}"
                        }
                        (fname, fargs)
                      }
                      _ => ("", "{}")
                    }
                    let parsed_args = @json.parse(raw_args) catch {
                      _ => Json::object(Map([]))
                    }
                    ctx.logger.debug("kimi-search tool_call", fields=[
                      ("tool_name", Json::string(fn_name)),
                      ("args", parsed_args),
                    ])
                    let tool_result : Json = if fn_name == "$web_search" {
                      parsed_args
                    } else {
                      Json::object(
                        Map([("error", Json::string("unknown tool"))]),
                      )
                    }
                    messages.push(
                      Json::object(
                        Map([
                          ("role", Json::string("tool")),
                          ("tool_call_id", Json::string(call_id)),
                          ("name", Json::string(fn_name)),
                          ("content", Json::string(tool_result.stringify())),
                        ]),
                      ),
                    )
                  }
                  _ => ()
                }
              }
            _ => ()
          }
        }
        _ => break
      }
    } else {
      result_text = match msg_json {
        Some(Object(msg_obj)) =>
          match msg_obj.get("content") {
            Some(String(s)) => s
            _ => ""
          }
        _ => ""
      }
    }
  }

  let final_text = if result_text.is_empty() {
    "未获取到搜索结果"
  } else {
    result_text
  }
  WebSearchResult::WebSearchResult(final_text)
}
