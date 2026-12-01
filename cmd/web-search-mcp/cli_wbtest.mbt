///|
test "parse_cli defaults to HTTP transport with env fallbacks" {
  let empty_env : Map[String, String] = Map([])
  match parse_cli(argv=[], env_vars=empty_env) {
    Run(opts) => {
      assert_eq(opts.transport, TransportMode::Http)
      assert_eq(opts.host, "127.0.0.1")
      assert_eq(opts.port, 3000)
      assert_eq(opts.path, "/mcp")
      assert_eq(opts.default_search, None)
    }
    ShowText(_) => fail("expected Run")
  }

  let env_vars : Map[String, String] = Map([
    ("HOST", "0.0.0.0"),
    ("PORT", "8088"),
    ("MCP_TRANSPORT", "stdio"),
  ])
  match parse_cli(argv=[], env_vars~) {
    Run(opts) => {
      assert_eq(opts.transport, TransportMode::Stdio)
      assert_eq(opts.host, "0.0.0.0")
      assert_eq(opts.port, 8088)
    }
    ShowText(_) => fail("expected Run")
  }
}

///|
test "parse_cli supports --stdio, -s, --transport, and stdio/http subcommands" {
  let empty_env : Map[String, String] = Map([])
  match
    parse_cli(argv=["--stdio", "--default-search", "kimi"], env_vars=empty_env) {
    Run(opts) => {
      assert_eq(opts.transport, TransportMode::Stdio)
      assert_eq(opts.default_search, Some("kimi"))
    }
    ShowText(_) => fail("expected Run")
  }

  match parse_cli(argv=["-s"], env_vars=empty_env) {
    Run(opts) => assert_eq(opts.transport, TransportMode::Stdio)
    ShowText(_) => fail("expected Run")
  }

  match
    parse_cli(
      argv=["stdio", "--max-concurrency", "8", "--max-pending", "32", "-v"],
      env_vars=empty_env,
    ) {
    Run(opts) => {
      assert_eq(opts.transport, TransportMode::Stdio)
      assert_eq(opts.max_concurrency, 8)
      assert_eq(opts.max_pending, 32)
      assert_true(opts.verbose)
    }
    ShowText(_) => fail("expected Run")
  }

  match
    parse_cli(
      argv=[
        "http", "--host", "0.0.0.0", "--port", "4000", "--path", "custom-mcp",
      ],
      env_vars=Map([("MCP_TRANSPORT", "stdio")]),
    ) {
    Run(opts) => {
      assert_eq(opts.transport, TransportMode::Http)
      assert_eq(opts.host, "0.0.0.0")
      assert_eq(opts.port, 4000)
      assert_eq(opts.path, "/custom-mcp")
    }
    ShowText(_) => fail("expected Run")
  }
}

///|
test "parse_cli handles --help, --version, and invalid transport" {
  let empty_env : Map[String, String] = Map([])
  match parse_cli(argv=["--help"], env_vars=empty_env) {
    ShowText(text) => {
      assert_true(text.contains("web-search-mcp"))
      assert_true(text.contains("stdio"))
      assert_true(text.contains("http"))
    }
    Run(_) => fail("expected Help text")
  }

  match parse_cli(argv=["--version"], env_vars=empty_env) {
    ShowText(text) => assert_true(text.contains("0.1.0"))
    Run(_) => fail("expected Version text")
  }

  try parse_cli(argv=["--transport", "websocket"], env_vars=empty_env) catch {
    err => assert_true("\{err}".contains("Invalid transport"))
  } noraise {
    _ => fail("expected InvalidTransport error")
  }
}
