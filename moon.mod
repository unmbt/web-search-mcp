name = "unmbt/web-search-mcp"

version = "0.1.0"

readme = "README.mbt.md"

repository = "https://github.com/unmbt/web-search-mcp"

license = "MIT"

keywords = [ "mcp", "web-search", "ciallo", "cac", "stdio", "http", "ai" ]

preferred_target = "native"

supported_targets = "-all+native+js"

description = "Multi-provider web search MCP server built with unmbt/ciallo and unmbt/cac, supporting Streamable HTTP and Stdio transports."

import {
  "unmbt/cac@0.1.1",
  "unmbt/webstd@0.1.1",
  "unmbt/ciallo@0.1.1",
  "unmbt/ciallo-log@0.2.0",
  "unmbt/ciallo-mcp@0.2.0",
  "unmbt/ciallo-native@0.2.0",
  "unmbt/ciallo-js@0.2.0",
}
