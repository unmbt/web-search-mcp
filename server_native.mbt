///|
/// Starts the Streamable HTTP MCP server on the Native target using `unmbt/ciallo-native`.
pub async fn serve_http(
  host~ : String = default_host,
  port~ : Int32 = default_port,
  config~ : ServerConfig = ServerConfig::ServerConfig(),
  on_listen? : (Int32) -> Unit,
) -> Unit {
  let app = create_http_app(config~)
  let opts = @ciallo_native.NativeServerOptions::NativeServerOptions(
    host~,
    port~,
  )
  @ciallo_native.serve(app, options=opts, on_listen?)
}
