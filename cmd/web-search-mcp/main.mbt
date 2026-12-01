///|
async fn main {
  @async.pause()
  let action = parse_cli() catch {
    err => {
      let logger = @ciallo_log.Logger::stderr(
        format=@ciallo_log.LogFormat::Pretty,
      )
      logger.error("CLI argument error: \{err}")
      return
    }
  }
  match action {
    ShowText(text) => println(text)
    Run(opts) => {
      let min_level = if opts.verbose {
        @ciallo_log.LogLevel::Debug
      } else {
        @ciallo_log.LogLevel::Info
      }
      let logger = @ciallo_log.Logger::stderr(min_level~)
      let registry = @wsm.ProviderRegistry::default()
      let default_params = @wsm.create_env_params(registry~)
      match opts.default_search {
        Some(name) => default_params.set("default-search", name)
        None => ()
      }
      let config = @wsm.ServerConfig::ServerConfig(
        path=opts.path,
        timeout_ms=opts.timeout_ms,
        default_params~,
        registry~,
        logger~,
      )
      match opts.transport {
        Stdio => {
          logger.info("Starting web-search-mcp in stdio mode", fields=[
            (
              "available_providers",
              Json::array(
                registry
                .available_providers(default_params)
                .map(p => Json::string(p.name())),
              ),
            ),
          ])
          let stdio_opts = @mcp_stdio.StdioServerOptions::StdioServerOptions(
            max_concurrency=opts.max_concurrency,
            max_pending=opts.max_pending,
          )
          @wsm.serve_stdio(config~, options=stdio_opts)
        }
        Http => {
          let providers = registry.provider_names().join(", ")
          @wsm.serve_http(host=opts.host, port=opts.port, config~, on_listen=actual_port => {
            let endpoint = "http://\{opts.host}:\{actual_port}\{opts.path}"
            println("MCP Server running at \{endpoint}")
            println("Example: POST \{endpoint}?kimi-apiKey=YOUR_KEY")
            println("Supported providers: \{providers}")
          })
        }
      }
    }
  }
}
