///|
extern "js" fn js_wait_for_shutdown() -> @js_async.Promise[Unit] =
  #| () => new Promise((resolve) => {
  #|   const proc = globalThis.process;
  #|   if (!proc || typeof proc.once !== "function") {
  #|     resolve();
  #|     return;
  #|   }
  #|   let done = false;
  #|   const finish = () => {
  #|     if (done) return;
  #|     done = true;
  #|     proc.off("SIGINT", finish);
  #|     proc.off("SIGTERM", finish);
  #|     resolve();
  #|   };
  #|   proc.once("SIGINT", finish);
  #|   proc.once("SIGTERM", finish);
  #| })

///|
/// Starts the Streamable HTTP MCP server on Node.js 18+ or Bun 1.x using `unmbt/ciallo-js`
/// and keeps running until `SIGINT` or `SIGTERM` is received.
pub async fn serve_http(
  host~ : String = default_host,
  port~ : Int32 = default_port,
  config~ : ServerConfig = ServerConfig::ServerConfig(),
  on_listen? : (Int32) -> Unit,
) -> Unit {
  let app = create_http_app(config~)
  let srv = @ciallo_js.serve(app, host~, port~, on_listen?)
  js_wait_for_shutdown().wait()
  srv.close()
}
