///|
/// Registry holding available `SearchProvider` instances and resolving the `web-search` alias.
pub struct ProviderRegistry {
  priv providers_list : Array[&SearchProvider]
}

///|
pub fn ProviderRegistry::ProviderRegistry(
  providers~ : Array[&SearchProvider] = [],
) -> ProviderRegistry raise SearchError {
  let reg = { providers_list: [], }
  for p in providers {
    ignore(reg.register(p))
  }
  reg
}

///|
/// Creates a registry pre-populated with all 6 built-in providers:
/// `kimi`, `zai`, `volces`, `tencentmaas`, `aliyuncs`, and `deepseek`.
pub fn ProviderRegistry::default() -> ProviderRegistry {
  {
    providers_list: [
      KimiProvider::KimiProvider(),
      ZaiProvider::ZaiProvider(),
      VolcesProvider::VolcesProvider(),
      TencentmaasProvider::TencentmaasProvider(),
      AliyuncsProvider::AliyuncsProvider(),
      DeepseekProvider::DeepseekProvider(),
    ],
  }
}

///|
pub fn ProviderRegistry::register(
  self : ProviderRegistry,
  provider : &SearchProvider,
) -> ProviderRegistry raise SearchError {
  let target_name = provider.name()
  for existing in self.providers_list {
    if existing.name() == target_name {
      raise DuplicateProvider(target_name)
    }
  }
  self.providers_list.push(provider)
  self
}

///|
pub fn ProviderRegistry::unregister(
  self : ProviderRegistry,
  name : String,
) -> Bool {
  for i, existing in self.providers_list {
    if existing.name() == name {
      ignore(self.providers_list.remove(i))
      return true
    }
  }
  false
}

///|
pub fn ProviderRegistry::get_provider(
  self : ProviderRegistry,
  name : String,
) -> &SearchProvider? {
  for existing in self.providers_list {
    if existing.name() == name {
      return Some(existing)
    }
  }
  None
}

///|
pub fn ProviderRegistry::providers(
  self : ProviderRegistry,
) -> Array[&SearchProvider] {
  self.providers_list.copy()
}

///|
pub fn ProviderRegistry::provider_names(
  self : ProviderRegistry,
) -> Array[String] {
  self.providers_list.map(p => p.name())
}

///|
/// Returns true iff all `required_params` for `provider` are present and non-empty in `params`.
pub fn is_provider_available(
  provider : &SearchProvider,
  params : SearchParams,
) -> Bool {
  for req in provider.required_params() {
    if !params.has(req) {
      return false
    }
  }
  true
}

///|
/// Returns all registered providers whose required parameters are satisfied by `params`.
pub fn ProviderRegistry::available_providers(
  self : ProviderRegistry,
  params : SearchParams,
) -> Array[&SearchProvider] {
  let out : Array[&SearchProvider] = []
  for p in self.providers_list {
    if is_provider_available(p, params) {
      out.push(p)
    }
  }
  out
}

///|
/// Resolves the `default-search` target provider if configured and available.
pub fn ProviderRegistry::default_search_provider(
  self : ProviderRegistry,
  params : SearchParams,
) -> &SearchProvider? {
  match params.get("default-search") {
    Some(target_name) =>
      match self.get_provider(target_name) {
        Some(p) if is_provider_available(p, params) => Some(p)
        _ => None
      }
    None => None
  }
}

///|
/// Calls a provider tool by name (supporting the `web-search` alias when `default-search` is set).
pub async fn ProviderRegistry::call_tool(
  self : ProviderRegistry,
  tool_name : String,
  query : String,
  params : SearchParams,
  ctx~ : SearchContext = SearchContext::SearchContext(),
) -> WebSearchResult raise SearchError {
  let trimmed_query = query.trim().to_owned()
  if trimmed_query.is_empty() {
    return WebSearchResult::WebSearchResult("请输入搜索关键词")
  }
  let resolved_name = if tool_name == "web-search" {
    match params.get("default-search") {
      Some(default_name) => "\{default_name}-search"
      None =>
        raise ToolNotFound("No default-search configured for web-search alias")
    }
  } else {
    tool_name
  }
  for provider in self.providers_list {
    if provider.tool_name() == resolved_name &&
      is_provider_available(provider, params) {
      return provider.search(trimmed_query, params, ctx)
    }
  }
  raise ToolNotFound("Tool '\{tool_name}' not found or not configured")
}
