# ---------------------------------------------------------------------------
# anitatorta.hu — alias domain (the business name without the "i"). Serves
# nothing itself: every request is 301'd at the edge to anitatortai.hu, and the
# domain declares that it never sends or receives mail, so nobody can spoof it.
# ---------------------------------------------------------------------------

locals {
  anitatorta_zone_id = "a226113a5c730bd6013df2a2245410b4"
}

# --- Web: originless placeholders, proxied so the redirect ruleset runs -----
# 192.0.2.1 (TEST-NET-1) is never contacted; the edge redirects first.

import {
  to = cloudflare_dns_record.anitatorta_apex
  id = "a226113a5c730bd6013df2a2245410b4/989f8fc85cb472256a37361e10749e56"
}

resource "cloudflare_dns_record" "anitatorta_apex" {
  zone_id = local.anitatorta_zone_id
  name    = "anitatorta.hu"
  type    = "A"
  content = "192.0.2.1"
  proxied = true
  ttl     = 1
}

import {
  to = cloudflare_dns_record.anitatorta_www
  id = "a226113a5c730bd6013df2a2245410b4/72c92eddbf2d363195e23b7435104dec"
}

resource "cloudflare_dns_record" "anitatorta_www" {
  zone_id = local.anitatorta_zone_id
  name    = "www.anitatorta.hu"
  type    = "A"
  content = "192.0.2.1"
  proxied = true
  ttl     = 1
}

# --- Mail: none. Null MX (RFC 7505) + hard-fail SPF + reject DMARC ------------

resource "cloudflare_dns_record" "anitatorta_null_mx" {
  zone_id  = local.anitatorta_zone_id
  name     = "anitatorta.hu"
  type     = "MX"
  content  = "."
  priority = 0
  proxied  = false
  ttl      = 1
}

resource "cloudflare_dns_record" "anitatorta_spf" {
  zone_id = local.anitatorta_zone_id
  name    = "anitatorta.hu"
  type    = "TXT"
  content = "\"v=spf1 -all\""
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "anitatorta_dmarc" {
  zone_id = local.anitatorta_zone_id
  name    = "_dmarc.anitatorta.hu"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject\""
  proxied = false
  ttl     = 1
}

# --- DNSSEC (needs the DS at the .hu registrar; see output) ------------------

resource "cloudflare_zone_dnssec" "anitatorta" {
  zone_id = local.anitatorta_zone_id
  status  = "active"
}

output "anitatorta_ds" {
  description = "DS record to add at the anitatorta.hu registrar"
  value       = cloudflare_zone_dnssec.anitatorta.ds
}

# --- Edge redirect: apex + www → https://anitatortai.hu<path>?<query> --------
# Replaces the dashboard's two rules (a www→apex template that only matched
# https://, then apex→anitatortai.hu), which left http://www.anitatorta.hu
# falling through to the placeholder origin. One rule, one hop.

import {
  to = cloudflare_ruleset.anitatorta_redirect
  id = "zones/a226113a5c730bd6013df2a2245410b4/5692f0796f1a47fdbd55c33be944c563"
}

resource "cloudflare_ruleset" "anitatorta_redirect" {
  zone_id = local.anitatorta_zone_id
  name    = "default" # dashboard-created entrypoint; renaming would force a replace
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [
    {
      enabled     = true
      description = "Redirect anitatorta.hu and www to anitatortai.hu, preserving path + query"
      action      = "redirect"

      action_parameters = {
        from_value = {
          status_code           = 301
          preserve_query_string = true

          target_url = {
            expression = "concat(\"https://anitatortai.hu\", http.request.uri.path)"
          }
        }
      }

      expression = "(http.host in {\"anitatorta.hu\" \"www.anitatorta.hu\"})"
    }
  ]
}
