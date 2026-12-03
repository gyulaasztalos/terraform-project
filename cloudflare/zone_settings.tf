# ---------------------------------------------------------------------------
# Zone security settings for every zone, as code. Before this they were
# dashboard-only and had drifted: asztalos.net and anitatorta.hu still allowed
# TLS 1.0, served plain HTTP and ran SSL mode "Full" (unvalidated origin).
#
# Needs the Terraform Cloud token to have, on all three zones:
#   Zone Settings: Edit, Bot Management: Edit
# (see README.md).
# ---------------------------------------------------------------------------

locals {
  zone_ids = {
    "asztalos.net"   = "c292442e09dde675d6f337a5f4d9e7a6"
    "anitatortai.hu" = local.anitatortai_zone_id
    "anitatorta.hu"  = local.anitatorta_zone_id
  }

  # Same baseline everywhere. Nothing here affects search-engine crawling.
  zone_settings_baseline = {
    ssl                      = "strict" # validate the origin cert (tunnels/redirects make it moot, but no footgun)
    always_use_https         = "on"
    min_tls_version          = "1.2"
    tls_1_3                  = "on"
    automatic_https_rewrites = "on"
    security_level           = "medium" # "high" challenges CGNAT/VPN visitors
    browser_check            = "on"
    "0rtt"                   = "off" # no replayable early data
  }

  # HSTS per zone. The app does not send HSTS itself; nosniff stays off because
  # cake-order already sends X-Content-Type-Options.
  #   anitatortai.hu: as configured before (6 months, subdomains, preload flag).
  #   anitatorta.hu:  redirect-only domain, no subdomains in use.
  #   asztalos.net:   only the proxied hosts get the header; includeSubDomains
  #                   stays off because *.local.asztalos.net may be plain HTTP.
  hsts = {
    "anitatortai.hu" = { include_subdomains = true, preload = true }
    "anitatorta.hu"  = { include_subdomains = true, preload = false }
    "asztalos.net"   = { include_subdomains = false, preload = false }
  }
}

resource "cloudflare_zone_setting" "baseline" {
  for_each = {
    for pair in setproduct(keys(local.zone_ids), keys(local.zone_settings_baseline)) :
    "${pair[0]}/${pair[1]}" => { zone = pair[0], setting = pair[1] }
  }

  zone_id    = local.zone_ids[each.value.zone]
  setting_id = each.value.setting
  value      = local.zone_settings_baseline[each.value.setting]
}

resource "cloudflare_zone_setting" "hsts" {
  for_each = local.hsts

  zone_id    = local.zone_ids[each.key]
  setting_id = "security_header"
  value = {
    strict_transport_security = {
      enabled            = true
      max_age            = 15552000 # 6 months
      include_subdomains = each.value.include_subdomains
      preload            = each.value.preload
      nosniff            = false
    }
  }
}

# The public business site must stay fully crawlable, so pin the bot features
# that could challenge or block crawlers to OFF (a dashboard toggle or a new
# Cloudflare default can't silently flip them):
# - Bot Fight Mode can't exempt verified bots on Free, so it may challenge
#   Googlebot/Bingbot.
# - AI-bot blocking and the AI Labyrinth would also hide the site from AI search
#   assistants (ChatGPT search, Perplexity, ...).
# - The app serves its own robots.txt + sitemap.
resource "cloudflare_bot_management" "anitatortai" {
  zone_id               = local.anitatortai_zone_id
  fight_mode            = false
  ai_bots_protection    = "disabled"
  crawler_protection    = "disabled"
  is_robots_txt_managed = false
}
