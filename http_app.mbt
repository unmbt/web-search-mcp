///|
fn apply_cors_headers(headers : @http.Headers) -> Unit {
  headers.set("access-control-allow-origin", "*")
  headers.set("access-control-allow-methods", "GET, POST, OPTIONS")
  headers.set(
    "access-control-allow-headers", "Content-Type, Mcp-Session-Id, Mcp-Protocol-Version, Mcp-Method, Mcp-Name, Authorization",
  )
  headers.set(
    "access-control-expose-headers", "Mcp-Protocol-Version, Mcp-Method, Mcp-Name",
  )
}

///|
fn normalize_http_jsonrpc(
  payload : @json.Json,
  header_method : String?,
  header_name : String?,
) -> @json.Json {
  match payload {
    Object(raw) => {
      let obj : Map[String, Json] = Map([])
      raw.each((k, v) => obj[k] = v)
      match header_method {
        Some(m) if !m.is_empty() && !obj.contains("method") =>
          obj["method"] = Json::string(m)
        _ => ()
      }
      match header_name {
        Some(name) if !name.is_empty() => {
          let params_map : Map[String, Json] = match obj.get("params") {
            Some(Object(existing)) => {
              let copy : Map[String, Json] = Map([])
              existing.each((k, v) => copy[k] = v)
              copy
            }
            _ => Map([])
          }
          if !params_map.contains("name") {
            params_map["name"] = Json::string(name)
          }
          obj["params"] = Json::object(params_map)
        }
        _ => ()
      }
      if !obj.contains("jsonrpc") {
        obj["jsonrpc"] = Json::string("2.0")
      }
      Json::object(obj)
    }
    other => other
  }
}

///|
/// Builds a `@core.App` serving the Streamable HTTP MCP endpoint (default `/mcp`)
/// plus `/health` and CORS preflight handling.
///
/// Each `POST /mcp` request dynamically merges URL query parameters over
/// `config.default_params`, enabling per-client provider credentials and
/// `default-search` aliases without restarting the server.
pub fn create_http_app(
  config~ : ServerConfig = ServerConfig::ServerConfig(),
) -> @core.App raise @core.AppBuildError {
  let app = @core.App::App()
  let endpoint = config.path

  ignore(
    app.on_request(ctx => {
      if ctx.request().meth == @http.Method::Options {
        let h = @http.Headers::Headers()
        apply_cors_headers(h)
        Some(@http.Response::empty(status=204, headers=h))
      } else {
        None
      }
    }),
  )

  ignore(
    app.on_after_handle(scope=@core.Scope::Global, (_ctx, resp) => {
      apply_cors_headers(resp.headers)
      resp
    }),
  )

  ignore(
    app.get("/health", _ctx => {
      let providers_json = config.registry
        .provider_names()
        .map(n => Json::string(n))
      @http.Response::json(
        Json::object(
          Map([
            ("status", Json::string("ok")),
            ("server", Json::string(config.server_name)),
            ("version", Json::string(config.server_version)),
            ("path", Json::string(endpoint)),
            ("providers", Json::array(providers_json)),
          ]),
        ),
      )
    }),
  )

  ignore(
    app.get(endpoint, _ctx => {
      let headers = @http.Headers::Headers(entries=[
        ("mcp-protocol-version", @ciallo_mcp.latest_protocol_version),
        ("allow", "GET, POST, OPTIONS"),
      ])
      @http.Response::text(
        "Subscription stream not supported directly via GET. Use POST for Streamable HTTP.",
        status=405,
        headers~,
      )
    }),
  )

  ignore(
    app.post(endpoint, ctx => {
      let query_map = ctx.queries() catch { _ => Map([]) }
      let query_params = SearchParams::from_query_map(query_map)
      let effective_params = SearchParams::merge(
        config.default_params,
        query_params,
      )
      let mcp_server = build_mcp_server(effective_params, config~)

      let raw_body = ctx.text() catch {
        err => {
          config.logger.error("failed to read HTTP request body", fields=[
            ("error", Json::string("\{err}")),
          ])
          let h = @http.Headers::Headers(entries=[
            ("mcp-protocol-version", mcp_server.negotiated_protocol_version()),
          ])
          return @http.Response::text(
            "Invalid JSON or Processing Error",
            status=400,
            headers=h,
          )
        }
      }
      let trimmed_body = raw_body.trim().to_owned()
      let parsed_payload : Json = if trimmed_body.is_empty() {
        Json::object(Map([]))
      } else {
        @json.parse(trimmed_body) catch {
          err => {
            config.logger.error("invalid JSON-RPC payload", fields=[
              ("error", Json::string("\{err}")),
            ])
            let h = @http.Headers::Headers(entries=[
              ("mcp-protocol-version", mcp_server.negotiated_protocol_version()),
            ])
            return @http.Response::text(
              "Invalid JSON or Processing Error",
              status=400,
              headers=h,
            )
          }
        }
      }
      let payload = normalize_http_jsonrpc(
        parsed_payload,
        ctx.header("mcp-method"),
        ctx.header("mcp-name"),
      )

      let accept = ctx.header("accept").unwrap_or("").to_lower()
      let accepts_sse = accept.contains("text/event-stream")
      let accepts_json = accept.contains("application/json") ||
        accept.is_empty()

      // MCP 2026-07-28 `subscriptions/listen` handler (ack-first SSE + graceful close result)
      match payload {
        Object(obj) if obj.get("method") ==
          Some(Json::string("subscriptions/listen")) => {
          let proto_ver = @ciallo_mcp.modern_protocol_versions[0]
          let req_id = obj.get("id").unwrap_or(Json::null())
          let honored : Map[String, Json] = Map([])
          match obj.get("params") {
            Some(Object(p)) =>
              match p.get("notifications") {
                Some(Object(filter)) =>
                  if filter.get("toolsListChanged") == Some(Json::boolean(true)) {
                    honored["toolsListChanged"] = Json::boolean(true)
                  }
                _ => ()
              }
            _ => ()
          }
          let ack_notif = Json::object(
            Map([
              ("jsonrpc", Json::string("2.0")),
              (
                "method",
                Json::string("notifications/subscriptions/acknowledged"),
              ),
              (
                "params",
                Json::object(
                  Map([
                    (
                      "_meta",
                      Json::object(
                        Map([("io.modelcontextprotocol/subscriptionId", req_id)]),
                      ),
                    ),
                    ("notifications", Json::object(honored)),
                  ]),
                ),
              ),
            ]),
          )
          let close_result = Json::object(
            Map([
              ("jsonrpc", Json::string("2.0")),
              ("id", req_id),
              (
                "result",
                Json::object(
                  Map([
                    ("resultType", Json::string("complete")),
                    (
                      "_meta",
                      Json::object(
                        Map([
                          ("io.modelcontextprotocol/subscriptionId", req_id),
                          (
                            "io.modelcontextprotocol/serverInfo",
                            mcp_server.server_info().to_json(),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          )
          if accepts_sse {
            let h = @http.Headers::Headers(entries=[
              ("mcp-protocol-version", proto_ver),
              ("cache-control", "no-cache, no-transform"),
            ])
            let frames = [
              @http.SseEvent::SseEvent(
                event="message",
                data=ack_notif.stringify(),
              ),
              @http.SseEvent::SseEvent(
                event="message",
                data=close_result.stringify(),
              ),
            ]
            let idx = Ref(0)
            return @http.Response::sse_events(
              () => {
                if idx.val < frames.length() {
                  let ev = frames[idx.val]
                  idx.val = idx.val + 1
                  Some(ev)
                } else {
                  None
                }
              },
              headers=h,
            )
          }
          let h = @http.Headers::Headers(entries=[
            ("mcp-protocol-version", proto_ver),
          ])
          return @http.Response::json(close_result, headers=h)
        }
        _ => ()
      }

      let fwd_headers = @http.Headers::Headers()
      for
        key in [
          "authorization", "traceparent", "tracestate", "mcp-session-id", "mcp-protocol-version",
        ] {
        match ctx.header(key) {
          Some(v) => fwd_headers.set(key, v)
          None => ()
        }
      }

      let emitted_notifications : Array[Json] = []
      let detailed = mcp_server.handle_jsonrpc_detailed(
        payload,
        env=ctx.env(),
        exec_ctx=ctx.exec_ctx(),
        headers=fwd_headers,
        transport=@ciallo_mcp.McpTransport::StreamableHttp,
        on_notification=n => emitted_notifications.push(n),
      )

      let resp_headers = @http.Headers::Headers(entries=[
        ("mcp-protocol-version", detailed.protocol_version),
      ])

      match detailed.response {
        None => @http.Response::empty(status=202, headers=resp_headers)
        Some(resp_json) =>
          if detailed.http_status != 200 {
            @http.Response::json(
              resp_json,
              status=detailed.http_status,
              headers=resp_headers,
            )
          } else if accepts_sse &&
            (!emitted_notifications.is_empty() || !accepts_json) {
            let events : Array[@http.SseEvent] = []
            for n in emitted_notifications {
              events.push(
                @http.SseEvent::SseEvent(event="message", data=n.stringify()),
              )
            }
            events.push(
              @http.SseEvent::SseEvent(
                event="message",
                data=resp_json.stringify(),
              ),
            )
            let idx = Ref(0)
            @http.Response::sse_events(
              () => {
                if idx.val < events.length() {
                  let ev = events[idx.val]
                  idx.val = idx.val + 1
                  Some(ev)
                } else {
                  None
                }
              },
              headers=resp_headers,
            )
          } else {
            @http.Response::json(resp_json, headers=resp_headers)
          }
      }
    }),
  )

  app
}
