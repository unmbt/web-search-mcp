///|
/// Key-value parameter bag for search providers (URL query params or env-derived params).
#derive(Eq, @debug.Debug)
pub struct SearchParams {
  priv values : Map[String, String]
}

///|
pub fn SearchParams::SearchParams(
  entries~ : Array[(String, String)] = [],
) -> SearchParams {
  let values : Map[String, String] = Map([])
  for entry in entries {
    let (k, v) = entry
    let trimmed = v.trim().to_owned()
    if !trimmed.is_empty() {
      values[k] = trimmed
    }
  }
  { values, }
}

///|
pub fn SearchParams::from_map(values : Map[String, String]) -> SearchParams {
  let out : Map[String, String] = Map([])
  values.each((k, v) => {
    let trimmed = v.trim().to_owned()
    if !trimmed.is_empty() {
      out[k] = trimmed
    }
  })
  { values: out, }
}

///|
/// Constructs `SearchParams` from a parsed URL query map (`Map[String, Array[String]]`),
/// taking the first non-empty value for each parameter key.
pub fn SearchParams::from_query_map(
  queries : Map[String, Array[String]],
) -> SearchParams {
  let out : Map[String, String] = Map([])
  queries.each((k, vals) => {
    for v in vals {
      let trimmed = v.trim().to_owned()
      if !trimmed.is_empty() {
        out[k] = trimmed
        break
      }
    }
  })
  { values: out, }
}

///|
pub fn SearchParams::get(self : SearchParams, key : String) -> String? {
  match self.values.get(key) {
    Some(v) => {
      let trimmed = v.trim().to_owned()
      if trimmed.is_empty() {
        None
      } else {
        Some(trimmed)
      }
    }
    None => None
  }
}

///|
/// Looks up a `{provider}-{param}` value, falling back to `default_value`.
pub fn SearchParams::get_provider_param(
  self : SearchParams,
  provider : String,
  param : String,
  default_value? : String,
) -> String? {
  match self.get("\{provider}-\{param}") {
    Some(v) => Some(v)
    None => default_value
  }
}

///|
pub fn SearchParams::has(self : SearchParams, key : String) -> Bool {
  self.get(key) is Some(_)
}

///|
pub fn SearchParams::set(
  self : SearchParams,
  key : String,
  value : String,
) -> Unit {
  let trimmed = value.trim().to_owned()
  if !trimmed.is_empty() {
    self.values[key] = trimmed
  }
}

///|
pub fn SearchParams::is_empty(self : SearchParams) -> Bool {
  self.values.is_empty()
}

///|
pub fn SearchParams::entries(self : SearchParams) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  self.values.each((k, v) => out.push((k, v)))
  out
}

///|
/// Returns a new `SearchParams` containing all entries from `base`,
/// overlaid with entries from `overrides` (override wins on conflict).
pub fn SearchParams::merge(
  base : SearchParams,
  overrides : SearchParams,
) -> SearchParams {
  let out : Map[String, String] = Map([])
  base.values.each((k, v) => out[k] = v)
  overrides.values.each((k, v) => out[k] = v)
  { values: out, }
}

///|
/// Converts camelCase / hyphenated parameter names to UPPER_SNAKE_CASE.
/// For example: `"kimi-apiKey"` -> `"KIMI_API_KEY"`.
fn camel_to_upper_snake(input : String) -> String {
  let buf = StringBuilder()
  let mut prev_lower_or_digit = false
  for ch in input {
    if ch == '-' || ch == '_' {
      buf.write_char('_')
      prev_lower_or_digit = false
    } else if ch >= 'A' && ch <= 'Z' {
      if prev_lower_or_digit {
        buf.write_char('_')
      }
      buf.write_char(ch)
      prev_lower_or_digit = false
    } else if ch >= 'a' && ch <= 'z' {
      buf.write_char((ch.to_int() - 32).unsafe_to_char())
      prev_lower_or_digit = true
    } else {
      buf.write_char(ch)
      prev_lower_or_digit = ch >= '0' && ch <= '9'
    }
  }
  buf.to_string()
}

///|
fn strip_underscores(input : String) -> String {
  let buf = StringBuilder()
  for ch in input {
    if ch != '_' {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Returns the candidate environment variable names checked for a given
/// URL-style parameter name (matching `web-search-mcp` conventions).
pub fn parameter_env_names(parameter : String) -> Array[String] {
  let snake = camel_to_upper_snake(parameter)
  let compact = strip_underscores(snake)
  [
    parameter,
    parameter.to_upper(),
    snake,
    compact,
    "MCP_\{snake}",
    "WEB_SEARCH_MCP_\{snake}",
  ]
}

///|
/// Builds `SearchParams` from an environment map using all registered providers'
/// required & optional parameters plus `DEFAULT_SEARCH`.
pub fn create_env_params(
  registry~ : ProviderRegistry = ProviderRegistry::default(),
  env_vars~ : Map[String, String] = @env.get_env_vars(),
) -> SearchParams {
  let params = SearchParams::SearchParams()
  let seen : Map[String, Bool] = Map([])
  let param_names : Array[String] = []
  for provider in registry.providers() {
    for req in provider.required_params() {
      if !seen.contains(req) {
        seen[req] = true
        param_names.push(req)
      }
    }
    let pname = provider.name()
    for opt in provider.optional_params() {
      let full = "\{pname}-\{opt.name}"
      if !seen.contains(full) {
        seen[full] = true
        param_names.push(full)
      }
    }
  }
  for param in param_names {
    for env_name in parameter_env_names(param) {
      match env_vars.get(env_name) {
        Some(v) => {
          let trimmed = v.trim().to_owned()
          if !trimmed.is_empty() {
            params.set(param, trimmed)
            break
          }
        }
        None => ()
      }
    }
  }
  for
    env_name in [
      "default-search", "DEFAULT_SEARCH", "MCP_DEFAULT_SEARCH", "WEB_SEARCH_MCP_DEFAULT_SEARCH",
    ] {
    match env_vars.get(env_name) {
      Some(v) => {
        let trimmed = v.trim().to_owned()
        if !trimmed.is_empty() {
          params.set("default-search", trimmed)
          break
        }
      }
      None => ()
    }
  }
  params
}

///|
fn parse_int_or_default(raw : String, fallback : Int32) -> Int32 {
  @string.parse_int(raw.trim()) catch {
    _ => fallback
  }
}

///|
fn trim_trailing_slash(url : String) -> String {
  let mut end = url.length()
  while end > 0 && url.code_unit_at(end - 1) == '/' {
    end = end - 1
  }
  url[:end].to_owned()
}
