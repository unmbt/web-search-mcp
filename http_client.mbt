///|
/// Default JSON POST transport backed by `moonbitlang/core/async/http`.
pub async fn default_http_post(
  url : String,
  headers : Map[String, String],
  body : @json.Json,
  timeout_ms : Int32,
) -> HttpResponse raise SearchError {
  let req_headers : Map[@std_http.CaseInsensitiveString, String] = Map([])
  req_headers[@std_http.CaseInsensitiveString("content-type")] = "application/json"
  headers.each((k, v) => req_headers[@std_http.CaseInsensitiveString(k)] = v)
  let run_post = async fn() {
    let (resp, msg_body) = @std_http.post_json(url, body, headers=req_headers)
    let text = msg_body.text()
    HttpResponse::HttpResponse(status=resp.code, body=text)
  }
  let res_opt : HttpResponse? = if timeout_ms > 0 {
    @async.with_timeout_opt(timeout_ms, run_post) catch {
      err => raise NetworkError(provider="http", detail="\{err}")
    }
  } else {
    let res = run_post() catch {
      err => raise NetworkError(provider="http", detail="\{err}")
    }
    Some(res)
  }
  match res_opt {
    Some(resp) => resp
    None =>
      raise NetworkError(
        provider="http",
        detail="request timed out after \{timeout_ms}ms",
      )
  }
}

///|
async fn provider_http_post(
  provider : String,
  ctx : SearchContext,
  url : String,
  headers : Map[String, String],
  body : @json.Json,
) -> HttpResponse raise SearchError {
  (ctx.http_post)(url, headers, body, ctx.timeout_ms) catch {
    NetworkError(detail~, ..) => raise NetworkError(provider~, detail~)
    err => raise err
  }
}
