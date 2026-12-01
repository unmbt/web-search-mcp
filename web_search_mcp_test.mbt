///|
async fn read_json_line(r : @io.MemoryPipeRead) -> @json.Json? {
  match r.read_until(b"\n") {
    Some(bytes) => {
      let s = @utf8.decode(bytes)
      Some(@json.parse(s))
    }
    None => None
  }
}

///|
async fn read_all_json_lines(r : @io.MemoryPipeRead) -> Array[@json.Json] {
  let out : Array[@json.Json] = []
  for ;; {
    match read_json_line(r) {
      Some(j) => out.push(j)
      None => break
    }
  }
  out
}

///|
test "parameter_env_names and create_env_params map provider env vars" {
  let names = @wsm.parameter_env_names("kimi-apiKey")
  assert_true(names.contains("KIMI_API_KEY"))
  assert_true(names.contains("KIMIAPIKEY"))
  assert_true(names.contains("MCP_KIMI_API_KEY"))
  assert_true(names.contains("WEB_SEARCH_MCP_KIMI_API_KEY"))

  let env_vars : Map[String, String] = Map([
    ("KIMI_API_KEY", "sk-kimi-123"),
    ("MCP_KIMI_MODEL", "moonshot-v1-128k"),
    ("ALIYUNCS_API_KEY", "sk-ali-1"),
    ("ALIYUNCS_BASE_URL", "https://ws.cn-beijing.maas.aliyuncs.com/"),
    ("DEFAULT_SEARCH", "kimi"),
  ])
  let params = @wsm.create_env_params(env_vars~)
  assert_eq(params.get("kimi-apiKey"), Some("sk-kimi-123"))
  assert_eq(params.get("kimi-model"), Some("moonshot-v1-128k"))
  assert_eq(params.get("aliyuncs-apiKey"), Some("sk-ali-1"))
  assert_eq(
    params.get("aliyuncs-baseUrl"),
    Some("https://ws.cn-beijing.maas.aliyuncs.com/"),
  )
  assert_eq(params.get("default-search"), Some("kimi"))

  let registry = @wsm.ProviderRegistry::default()
  let avail = registry.available_providers(params).map(p => p.name())
  assert_eq(avail, ["kimi", "aliyuncs"])
  assert_eq(
    registry.default_search_provider(params).map(p => p.name()),
    Some("kimi"),
  )
}

///|
test "aliyuncs requires both apiKey and baseUrl to be available" {
  let registry = @wsm.ProviderRegistry::default()
  let partial = @wsm.SearchParams::SearchParams(entries=[
    ("aliyuncs-apiKey", "sk-only"),
  ])
  assert_eq(registry.available_providers(partial).length(), 0)

  let complete = @wsm.SearchParams::SearchParams(entries=[
    ("aliyuncs-apiKey", "sk-full"),
    ("aliyuncs-baseUrl", "https://ws.maas.aliyuncs.com"),
  ])
  assert_eq(registry.available_providers(complete).map(p => p.tool_name()), [
    "aliyuncs-search",
  ])
}

///|
async test "kimi provider handles multi-turn $web_search tool_calls" {
  let call_count = Ref(0)
  let captured_urls : Array[String] = []
  let captured_auth : Array[String?] = []
  let mock_post : @wsm.HttpPostFn = (url, headers, _body, _timeout) => {
    captured_urls.push(url)
    captured_auth.push(headers.get("Authorization"))
    call_count.val = call_count.val + 1
    if call_count.val == 1 {
      let body =
        #|{"choices":[{"finish_reason":"tool_calls","message":{"role":"assistant","content":"","tool_calls":[{"id":"call_1","type":"builtin_function","function":{"name":"$web_search","arguments":"{\"search_query\":\"moonbit\"}"}}]}}]}
      @wsm.HttpResponse::HttpResponse(status=200, body~)
    } else {
      let body =
        #|{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"MoonBit is a modern language."}}]}
      @wsm.HttpResponse::HttpResponse(status=200, body~)
    }
  }
  let ctx = @wsm.SearchContext::SearchContext(
    http_post=mock_post,
    logger=@ciallo_log.Logger::Logger(sink=@ciallo_log.MemorySink::MemorySink()),
  )
  let params = @wsm.SearchParams::SearchParams(entries=[
    ("kimi-apiKey", "sk-kimi-test"),
    ("default-search", "kimi"),
  ])
  let registry = @wsm.ProviderRegistry::default()
  let res = registry.call_tool("web-search", "moonbit", params, ctx~)
  assert_eq(call_count.val, 2)
  assert_eq(captured_urls, [
    "https://api.moonshot.cn/v1/chat/completions", "https://api.moonshot.cn/v1/chat/completions",
  ])
  assert_eq(captured_auth, [
    Some("Bearer sk-kimi-test"),
    Some("Bearer sk-kimi-test"),
  ])
  assert_eq(res.text, "MoonBit is a modern language.")
}

///|
async test "zai, volces, tencentmaas, and aliyuncs providers format responses" {
  let volces_tools_count = Ref(0)
  let mock_post : @wsm.HttpPostFn = (url, _headers, body, _timeout) => {
    if url.contains("bigmodel.cn") {
      @wsm.HttpResponse::HttpResponse(
        status=200,
        body="{\"search_result\":[{\"title\":\"T1\",\"content\":\"C1\",\"link\":\"https://a.test\"}]}",
      )
    } else if url.contains("volces.com") {
      match body {
        Object(m) =>
          match m.get("tools") {
            Some(Array(tools)) => volces_tools_count.val = tools.length()
            _ => ()
          }
        _ => ()
      }
      @wsm.HttpResponse::HttpResponse(
        status=200,
        body="{\"output\":[{\"type\":\"message\",\"content\":[{\"type\":\"output_text\",\"text\":\"Volces answer\"}]}]}",
      )
    } else if url.contains("tencentmaas.com") {
      @wsm.HttpResponse::HttpResponse(
        status=200,
        body="{\"choices\":[{\"message\":{\"content\":\"Tencent answer\"}}]}",
      )
    } else if url.contains("maas.aliyuncs.com/compatible-mode/v1/responses") {
      @wsm.HttpResponse::HttpResponse(
        status=200,
        body="{\"output\":[{\"type\":\"message\",\"content\":[{\"type\":\"output_text\",\"text\":\"Aliyuncs answer\"}]}]}",
      )
    } else {
      @wsm.HttpResponse::HttpResponse(status=404, body="not found")
    }
  }
  let ctx = @wsm.SearchContext::SearchContext(
    http_post=mock_post,
    logger=@ciallo_log.Logger::Logger(sink=@ciallo_log.MemorySink::MemorySink()),
  )
  let params = @wsm.SearchParams::SearchParams(entries=[
    ("zai-apiKey", "k1"),
    ("volces-apiKey", "k2"),
    ("volces-sources", "douyin,toutiao"),
    ("tencentmaas-apiKey", "k3"),
    ("aliyuncs-apiKey", "k4"),
    ("aliyuncs-baseUrl", "https://ws.maas.aliyuncs.com/"),
  ])
  let registry = @wsm.ProviderRegistry::default()

  let r_zai = registry.call_tool("zai-search", "hello", params, ctx~)
  assert_eq(r_zai.text, "[1] T1\nC1\n来源: https://a.test")

  let r_volces = registry.call_tool("volces-search", "hello", params, ctx~)
  assert_eq(volces_tools_count.val, 1)
  assert_eq(r_volces.text, "Volces answer")

  let r_tencent = registry.call_tool(
    "tencentmaas-search",
    "hello",
    params,
    ctx~,
  )
  assert_eq(r_tencent.text, "Tencent answer")

  let r_ali = registry.call_tool("aliyuncs-search", "hello", params, ctx~)
  assert_eq(r_ali.text, "Aliyuncs answer")

  let r_empty = registry.call_tool("zai-search", "   ", params, ctx~)
  assert_eq(r_empty.text, "请输入搜索关键词")
}

///|
async test "Streamable HTTP app dynamically discovers tools per URL query params" {
  let mock_post : @wsm.HttpPostFn = (_url, _headers, _body, _timeout) => {
    @wsm.HttpResponse::HttpResponse(
      status=200,
      body="{\"choices\":[{\"message\":{\"content\":\"HTTP search OK\"}}]}",
    )
  }
  let config = @wsm.ServerConfig::ServerConfig(
    http_post=mock_post,
    logger=@ciallo_log.Logger::Logger(sink=@ciallo_log.MemorySink::MemorySink()),
  )
  let app = @wsm.create_http_app(config~)

  // 1. Health endpoint
  let health_resp = app.fetch(
    @http.Request::Request(
      meth=@http.Method::Get,
      url="http://localhost/health",
    ),
  )
  assert_eq(health_resp.status, 200)
  assert_eq(health_resp.headers.get("access-control-allow-origin"), Some("*"))

  // 2. OPTIONS CORS preflight
  let opt_resp = app.fetch(
    @http.Request::Request(
      meth=@http.Method::Options,
      url="http://localhost/mcp",
    ),
  )
  assert_eq(opt_resp.status, 204)
  assert_eq(opt_resp.headers.get("access-control-allow-origin"), Some("*"))

  // 3. GET /mcp returns 405
  let get_resp = app.fetch(
    @http.Request::Request(meth=@http.Method::Get, url="http://localhost/mcp"),
  )
  assert_eq(get_resp.status, 405)

  // 4. POST /mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas -> tools/list
  let list_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    ),
  )
  let list_resp = app.fetch(list_req)
  assert_eq(list_resp.status, 200)
  let list_json = @json.parse(list_resp.body.read_all_text())
  let tool_names : Array[String] = []
  match list_json {
    Object(root) =>
      match root.get("result") {
        Some(Object(res)) =>
          match res.get("tools") {
            Some(Array(tools)) =>
              for t in tools {
                match t {
                  Object(to) =>
                    match to.get("name") {
                      Some(String(n)) => tool_names.push(n)
                      _ => ()
                    }
                  _ => ()
                }
              }
            _ => ()
          }
        _ => ()
      }
    _ => ()
  }
  assert_eq(tool_names, ["tencentmaas-search", "web-search"])

  // 5. POST /mcp without query params -> empty tools list (per-request isolation!)
  let empty_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}",
    ),
  )
  let empty_resp = app.fetch(empty_req)
  assert_eq(empty_resp.status, 200)
  match @json.parse(empty_resp.body.read_all_text()) {
    { "result": { "tools": Array(tools), .. }, .. } =>
      assert_eq(tools.length(), 0)
    _ => fail("expected empty tools array")
  }

  // 6. POST /mcp tools/call via web-search alias
  let call_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"web-search\",\"arguments\":{\"query\":\"moonbit\"}}}",
    ),
  )
  let call_resp = app.fetch(call_req)
  assert_eq(call_resp.status, 200)
  match @json.parse(call_resp.body.read_all_text()) {
    {
      "result": {
        "content": [{ "type": "text", "text": String(text), .. }, ..],
        ..
      },
      ..
    } => assert_eq(text, "HTTP search OK")
    other => fail("unexpected call response: \{other.stringify()}")
  }

  // 7. MCP 2026-07-28 server/discover offers supportedVersions + resultType + Mcp-Protocol-Version header
  let discover_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
      ("mcp-protocol-version", "2026-07-28"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"server/discover\",\"params\":{\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}}}",
    ),
  )
  let discover_resp = app.fetch(discover_req)
  assert_eq(discover_resp.status, 200)
  assert_eq(
    discover_resp.headers.get("mcp-protocol-version"),
    Some("2026-07-28"),
  )
  match @json.parse(discover_resp.body.read_all_text()) {
    {
      "result": {
        "resultType": "complete",
        "ttlMs": Number(0.0, ..),
        "cacheScope": "private",
        "supportedVersions": Array(versions),
        "_meta": {
          "io.modelcontextprotocol/serverInfo": { "name": "web-search-mcp", .. },
          ..
        },
        ..
      },
      ..
    } => assert_eq(versions, [Json::string("2026-07-28")])
    other => fail("unexpected discover response: \{other.stringify()}")
  }

  // 7b. MCP 2026-07-28 tools/list MUST include resultType, ttlMs, cacheScope, and _meta serverInfo
  let modern_list_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
      ("mcp-protocol-version", "2026-07-28"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":41,\"method\":\"tools/list\",\"params\":{\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}}}",
    ),
  )
  let modern_list_resp = app.fetch(modern_list_req)
  assert_eq(modern_list_resp.status, 200)
  assert_eq(
    modern_list_resp.headers.get("mcp-protocol-version"),
    Some("2026-07-28"),
  )
  match @json.parse(modern_list_resp.body.read_all_text()) {
    {
      "result": {
        "resultType": "complete",
        "ttlMs": Number(0.0, ..),
        "cacheScope": "private",
        "_meta": {
          "io.modelcontextprotocol/serverInfo": { "name": "web-search-mcp", .. },
          ..
        },
        "tools": Array(tools),
        ..
      },
      ..
    } => assert_eq(tools.length(), 2)
    other =>
      fail("unexpected 2026-07-28 tools/list response: \{other.stringify()}")
  }

  // 8. MCP 2026-07-28 stateless tools/call carries resultType="complete" and Mcp-Protocol-Version: 2026-07-28
  let modern_call_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?tencentmaas-apiKey=sk-t&default-search=tencentmaas",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
      ("mcp-protocol-version", "2026-07-28"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"web-search\",\"arguments\":{\"query\":\"moonbit\"},\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}}}",
    ),
  )
  let modern_call_resp = app.fetch(modern_call_req)
  assert_eq(modern_call_resp.status, 200)
  assert_eq(
    modern_call_resp.headers.get("mcp-protocol-version"),
    Some("2026-07-28"),
  )
  match @json.parse(modern_call_resp.body.read_all_text()) {
    {
      "result": {
        "resultType": "complete",
        "_meta": {
          "io.modelcontextprotocol/serverInfo": { "name": "web-search-mcp", .. },
          ..
        },
        "content": [{ "type": "text", "text": String(text), .. }, ..],
        ..
      },
      ..
    } => assert_eq(text, "HTTP search OK")
    other => fail("unexpected 2026-07-28 call response: \{other.stringify()}")
  }
}

///|
async test "Stdio transport via ciallo-mcp/stdio serve_io handles initialize, tools/list, and tools/call" {
  let mock_post : @wsm.HttpPostFn = (_url, _headers, _body, _timeout) => {
    @wsm.HttpResponse::HttpResponse(
      status=200,
      body="{\"search_result\":[{\"title\":\"MoonBit\",\"content\":\"Fast language\",\"link\":\"https://moonbitlang.com\"}]}",
    )
  }
  let config = @wsm.ServerConfig::ServerConfig(
    http_post=mock_post,
    logger=@ciallo_log.Logger::Logger(sink=@ciallo_log.MemorySink::MemorySink()),
  )
  let env_vars : Map[String, String] = Map([
    ("ZAI_API_KEY", "sk-zai-stdio"),
    ("DEFAULT_SEARCH", "zai"),
  ])
  let (in_r, in_w) = @io.memory_pipe()
  let (out_r, out_w) = @io.memory_pipe()
  let options = @mcp_stdio.StdioServerOptions::StdioServerOptions(
    install_signal_handlers=false,
  )

  @async.with_task_group(g => {
    g.spawn_bg(() => {
      @wsm.serve_io(in_r, out_w, config~, options~, env_vars~)
      out_w.close()
    })

    in_w.write(
      b"{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-11-25\",\"capabilities\":{},\"clientInfo\":{\"name\":\"test\",\"version\":\"1.0\"}}}\n",
    )
    in_w.write(
      b"{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}\n",
    )
    in_w.write(b"{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}\n")
    in_w.write(
      b"{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"web-search\",\"arguments\":{\"query\":\"moonbit\"}}}\n",
    )
    in_w.close()

    let responses = read_all_json_lines(out_r)
    assert_eq(responses.length(), 3)

    // Verify initialize response
    let mut found_init = false
    let mut found_tools = false
    let mut found_call = false
    for msg in responses {
      match msg {
        {
          "id": Number(1.0, ..),
          "result": { "serverInfo": { "name": "web-search-mcp", .. }, .. },
          ..
        } => found_init = true
        { "id": Number(2.0, ..), "result": { "tools": Array(tools), .. }, .. } => {
          assert_eq(tools.length(), 2)
          found_tools = true
        }
        {
          "id": Number(3.0, ..),
          "result": {
            "content": [{ "type": "text", "text": String(text), .. }, ..],
            ..
          },
          ..
        } => {
          assert_true(text.contains("MoonBit"))
          assert_true(text.contains("https://moonbitlang.com"))
          found_call = true
        }
        _ => ()
      }
    }
    assert_true(found_init)
    assert_true(found_tools)
    assert_true(found_call)
  })
}

///|
async test "deepseek provider supports /v1/tools/search and /v1/tools/fetch" {
  let captured_urls : Array[String] = []
  let captured_bodies : Array[@json.Json] = []
  let mock_post : @wsm.HttpPostFn = (url, _headers, body, _timeout) => {
    captured_urls.push(url)
    captured_bodies.push(body)
    if url.has_suffix("/v1/tools/search") {
      let resp =
        #|{"results":[{"rerank_score":2.4,"title":"DeepSeek V4 模型发布","url":"https://example.com/deepseek-v4","snippet":"短摘要","summary":"DeepSeek 发布了 V4 模型。","content":"DeepSeek V4 完整正文","site_name":"Example News","date":"2026-06-01T00:00:00+00:00","authority":3}]}
      @wsm.HttpResponse::HttpResponse(status=200, body=resp)
    } else if url.has_suffix("/v1/tools/fetch") {
      let resp =
        #|{"title":"Example article","content":"# Example article\n\nArticle content."}
      @wsm.HttpResponse::HttpResponse(status=200, body=resp)
    } else {
      @wsm.HttpResponse::HttpResponse(status=404, body="not found")
    }
  }
  let config = @wsm.ServerConfig::ServerConfig(
    http_post=mock_post,
    logger=@ciallo_log.Logger::Logger(sink=@ciallo_log.MemorySink::MemorySink()),
  )
  let app = @wsm.create_http_app(config~)

  // 1. tools/list exposes deepseek-search, web-search, and deepseek-fetch
  let list_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?deepseek-apiKey=sk-ds-1&deepseek-count=5&deepseek-need_content=true&default-search=deepseek",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    ),
  )
  let list_resp = app.fetch(list_req)
  assert_eq(list_resp.status, 200)
  let list_text = list_resp.body.read_all_text()
  assert_true(list_text.contains("deepseek-search"))
  assert_true(list_text.contains("web-search"))
  assert_true(list_text.contains("deepseek-fetch"))

  // 2. deepseek-search with need_content=true returns full content + metadata
  let search_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?deepseek-apiKey=sk-ds-1&deepseek-count=5&deepseek-need_content=true&default-search=deepseek",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"deepseek-search\",\"arguments\":{\"query\":\"DeepSeek V4 site:example.com\"}}}",
    ),
  )
  let search_resp = app.fetch(search_req)
  assert_eq(search_resp.status, 200)
  match @json.parse(search_resp.body.read_all_text()) {
    {
      "result": {
        "content": [{ "type": "text", "text": String(text), .. }, ..],
        ..
      },
      ..
    } => {
      assert_true(text.contains("DeepSeek V4 模型发布"))
      assert_true(text.contains("DeepSeek V4 完整正文"))
      assert_true(text.contains("https://example.com/deepseek-v4"))
    }
    other => fail("unexpected deepseek-search response: \{other.stringify()}")
  }

  // 3. deepseek-fetch returns Markdown
  let fetch_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?deepseek-apiKey=sk-ds-1",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"deepseek-fetch\",\"arguments\":{\"url\":\"https://example.com/article\"}}}",
    ),
  )
  let fetch_resp = app.fetch(fetch_req)
  assert_eq(fetch_resp.status, 200)
  match @json.parse(fetch_resp.body.read_all_text()) {
    {
      "result": {
        "content": [{ "type": "text", "text": String(text), .. }, ..],
        ..
      },
      ..
    } => {
      assert_true(text.contains("# Example article"))
      assert_true(text.contains("Article content."))
    }
    other => fail("unexpected deepseek-fetch response: \{other.stringify()}")
  }

  assert_eq(captured_urls, [
    "https://api.deepseek.com/v1/tools/search", "https://api.deepseek.com/v1/tools/fetch",
  ])
  match captured_bodies[0] {
    {
      "query": "DeepSeek V4 site:example.com",
      "count": Number(5.0, ..),
      "need_content": True,
      ..
    } => ()
    other => fail("unexpected deepseek search body: \{other.stringify()}")
  }

  // 4. deepseek-fetch rejects non-HTTP(S) url before hitting upstream
  let bad_fetch_req = @http.Request::Request(
    meth=@http.Method::Post,
    url="http://localhost/mcp?deepseek-apiKey=sk-ds-1",
    headers=@http.Headers::Headers(entries=[
      ("content-type", "application/json"),
    ]),
    body=@http.Body::Text(
      "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/call\",\"params\":{\"name\":\"deepseek-fetch\",\"arguments\":{\"url\":\"example.com\"}}}",
    ),
  )
  let bad_fetch_resp = app.fetch(bad_fetch_req)
  assert_eq(bad_fetch_resp.status, 200)
  match @json.parse(bad_fetch_resp.body.read_all_text()) {
    {
      "result": {
        "isError": True,
        "content": [{ "type": "text", "text": String(text), .. }, ..],
        ..
      },
      ..
    } => assert_true(text.contains("http:// 或 https://"))
    other =>
      fail("unexpected bad deepseek-fetch response: \{other.stringify()}")
  }
}
