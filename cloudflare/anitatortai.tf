# ---------------------------------------------------------------------------
# anitatortai.hu — public site for the family pastry business, served from the
# HomeLab k3s cluster through a Cloudflare Tunnel (cloudflared runs in the
# cake-order namespace; see the ArgoCD repo). DNS, edge redirects, WAF rules,
# the rate-limiting rule and DNSSEC are managed here; the tunnel itself and its
# ingress mapping are created in Zero Trust (see anitatortai-SETUP.md).
#
# The iCloud custom-domain MAIL records are managed here too, pinned DNS-only:
# a proxied (orange-cloud) DKIM CNAME silently breaks DKIM, which is exactly
# what happened while they were dashboard-managed.
# ---------------------------------------------------------------------------

locals {
  # Cloudflare → anitatortai.hu → Overview → API → Zone ID.
  anitatortai_zone_id = "94bb9c1d6ecc4db3dc899f9564def962"

  # The tunnel's routable hostname: "<TUNNEL-UUID>.cfargotunnel.com".
  # Get the UUID from Zero Trust → Networks → Tunnels → (your tunnel) → the
  # connector ID, or `cloudflared tunnel list`.
  anitatortai_tunnel_hostname = "224d999c-f4f7-4b6c-84b8-f196ae5093b8.cfargotunnel.com"

  # GO-LIVE SWITCH. While false, the apex is an originless placeholder
  # (proxied A 192.0.2.1) that the redirect ruleset below 301s to the Facebook
  # page. Flip to true to launch: the apex becomes a proxied CNAME to the tunnel
  # and the Facebook redirect rule disappears. (The record is replaced, so expect
  # a few seconds of 5xx on the apex during that apply.)
  anitatortai_live = false
}

# --- Web: apex + www (proxied / orange cloud) -------------------------------

import {
  to = cloudflare_dns_record.anitatortai_apex
  id = "94bb9c1d6ecc4db3dc899f9564def962/5191f14f7815199255d541393fabecdc"
}

# Live: CNAME to the tunnel (Cloudflare flattens a CNAME at the zone root).
# Pre-launch: 192.0.2.1 (TEST-NET-1) is never contacted; the edge answers every
# request with the Facebook redirect first.
resource "cloudflare_dns_record" "anitatortai_apex" {
  zone_id = local.anitatortai_zone_id
  name    = "anitatortai.hu"
  type    = local.anitatortai_live ? "CNAME" : "A"
  content = local.anitatortai_live ? local.anitatortai_tunnel_hostname : "192.0.2.1"
  proxied = true
  ttl     = 1 # 1 = automatic (required for proxied records)
}

# www is an alias of the apex; the redirect ruleset below 301s it to the apex at
# the edge (so it never reaches the tunnel). Proxied so the ruleset can run.
resource "cloudflare_dns_record" "anitatortai_www" {
  zone_id = local.anitatortai_zone_id
  name    = "www.anitatortai.hu"
  type    = "CNAME"
  content = "anitatortai.hu"
  proxied = true
  ttl     = 1
}

# Umami tracker (script + event collection) through the same tunnel. The WAF
# ruleset below lets only /script.js and /api/send through; the dashboard is
# internal-only (umami.local.asztalos.net).
import {
  to = cloudflare_dns_record.anitatortai_stats
  id = "94bb9c1d6ecc4db3dc899f9564def962/5423f98a6aec0fc03e2076d7e412eaa7"
}

resource "cloudflare_dns_record" "anitatortai_stats" {
  zone_id = local.anitatortai_zone_id
  name    = "stats.anitatortai.hu"
  type    = "CNAME"
  content = local.anitatortai_tunnel_hostname
  proxied = true
  ttl     = 1
}

# --- Mail: iCloud custom domain (DNS-only / grey cloud, never proxy) --------

import {
  to = cloudflare_dns_record.anitatortai_mx01
  id = "94bb9c1d6ecc4db3dc899f9564def962/a36183a038c3ef7c9932cadb2563f0f2"
}

resource "cloudflare_dns_record" "anitatortai_mx01" {
  zone_id  = local.anitatortai_zone_id
  name     = "anitatortai.hu"
  type     = "MX"
  content  = "mx01.mail.icloud.com"
  priority = 10
  proxied  = false
  ttl      = 1
}

import {
  to = cloudflare_dns_record.anitatortai_mx02
  id = "94bb9c1d6ecc4db3dc899f9564def962/9d96c21fb081e0bde928a394273f263c"
}

resource "cloudflare_dns_record" "anitatortai_mx02" {
  zone_id  = local.anitatortai_zone_id
  name     = "anitatortai.hu"
  type     = "MX"
  content  = "mx02.mail.icloud.com"
  priority = 10
  proxied  = false
  ttl      = 1
}

import {
  to = cloudflare_dns_record.anitatortai_spf
  id = "94bb9c1d6ecc4db3dc899f9564def962/c91633cb6a3ee6546e36c0a925c97f4a"
}

resource "cloudflare_dns_record" "anitatortai_spf" {
  zone_id = local.anitatortai_zone_id
  name    = "anitatortai.hu"
  type    = "TXT"
  content = "\"v=spf1 include:icloud.com ~all\""
  proxied = false
  ttl     = 1
}

import {
  to = cloudflare_dns_record.anitatortai_apple_domain
  id = "94bb9c1d6ecc4db3dc899f9564def962/1354b6ddf3b1aef68b00f9c2a551e512"
}

resource "cloudflare_dns_record" "anitatortai_apple_domain" {
  zone_id = local.anitatortai_zone_id
  name    = "anitatortai.hu"
  type    = "TXT"
  content = "\"apple-domain=i7i6HlgzmeLrkK6Y\""
  proxied = false
  ttl     = 1
}

# DKIM: this CNAME was proxied, so resolvers got Cloudflare A records instead of
# the CNAME and every DKIM lookup for d=anitatortai.hu came back empty.
import {
  to = cloudflare_dns_record.anitatortai_dkim
  id = "94bb9c1d6ecc4db3dc899f9564def962/30d55dfe2683daf8ef1a297b583d8195"
}

resource "cloudflare_dns_record" "anitatortai_dkim" {
  zone_id = local.anitatortai_zone_id
  name    = "sig1._domainkey.anitatortai.hu"
  type    = "CNAME"
  content = "sig1.dkim.anitatortai.hu.at.icloudmailadmin.com"
  proxied = false
  ttl     = 1
}

# DMARC: quarantine, same policy as asztalos.net (same iCloud setup, where SPF
# is aligned and DKIM signs as the custom domain). Was p=none, which lets anyone
# spoof info@anitatortai.hu to customers. Aggregate reports go to Cloudflare
# DMARC Management (Email → DMARC Management); the rua prefix is per zone.
import {
  to = cloudflare_dns_record.anitatortai_dmarc
  id = "94bb9c1d6ecc4db3dc899f9564def962/5f4702f160b93a9b54568beb74a1ad41"
}

resource "cloudflare_dns_record" "anitatortai_dmarc" {
  zone_id = local.anitatortai_zone_id
  name    = "_dmarc.anitatortai.hu"
  type    = "TXT"
  content = "\"v=DMARC1; p=quarantine; rua=mailto:5dfe915e33b646a096cabba13a0ac3d6@dmarc-reports.cloudflare.net\""
  proxied = false
  ttl     = 1
}

# --- DNSSEC ------------------------------------------------------------------
# Signs the zone at Cloudflare. It only becomes protective once the DS record
# (output `anitatortai_ds`) is added at the .hu registrar; until then the zone
# stays "pending" and resolves exactly as before.
resource "cloudflare_zone_dnssec" "anitatortai" {
  zone_id = local.anitatortai_zone_id
  status  = "active"
}

output "anitatortai_ds" {
  description = "DS record to add at the anitatortai.hu registrar"
  value       = cloudflare_zone_dnssec.anitatortai.ds
}

# --- Edge redirects ------------------------------------------------------------
# www → apex always; apex → Facebook page only until launch (anitatortai_live).
resource "cloudflare_ruleset" "anitatortai_www_to_apex" {
  zone_id = local.anitatortai_zone_id
  name    = "www.anitatortai.hu → apex redirect"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = concat(
    [
      {
        enabled     = true
        description = "Redirect www.anitatortai.hu to the apex, preserving path + query"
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

        expression = "http.host == \"www.anitatortai.hu\""
      }
    ],
    local.anitatortai_live ? [] : [
      {
        enabled     = true
        description = "Redirect to facebook"
        action      = "redirect"

        action_parameters = {
          from_value = {
            status_code           = 301
            preserve_query_string = true

            target_url = {
              value = "https://www.facebook.com/anitatortaihu/"
            }
          }
        }

        # security.txt is served by Cloudflare's edge feature (API-managed, see
        # CLOUDFLARE.md), but redirect rules run first, so it is exempted here.
        expression = "(http.host eq \"anitatortai.hu\" and http.request.uri.path ne \"/.well-known/security.txt\")"
      }
    ]
  )
}

# --- WAF custom rules (Free plan: 5 rules; 2 used, 3 kept for incidents) -----
# Neither rule touches anything a search engine crawls (/, pages, /static,
# /robots.txt, /sitemap.xml, /.well-known/).
resource "cloudflare_ruleset" "anitatortai_waf_custom" {
  zone_id     = local.anitatortai_zone_id
  name        = "anitatortai.hu custom rules"
  description = "Edge allow-listing for the Umami tracker and blocking of internal paths"
  kind        = "zone"
  phase       = "http_request_firewall_custom"

  rules = [
    {
      ref         = "stats_tracker_only"
      enabled     = true
      description = "stats.anitatortai.hu: only the Umami tracker script and event endpoint are public"
      action      = "block"
      expression  = "(http.host eq \"stats.anitatortai.hu\" and not http.request.uri.path in {\"/script.js\" \"/api/send\"})"
    },
    {
      ref         = "block_internal_paths"
      enabled     = true
      description = "Block /metrics and dotfiles (except /.well-known) on the public site"
      action      = "block"
      expression  = "(http.host in {\"anitatortai.hu\" \"www.anitatortai.hu\"} and (http.request.uri.path eq \"/metrics\" or starts_with(http.request.uri.path, \"/metrics/\") or (starts_with(http.request.uri.path, \"/.\") and not starts_with(http.request.uri.path, \"/.well-known/\"))))"
    }
  ]
}

# --- Rate limiting (Free plan: 1 rule, path-only match, 10 s / 10 s, per IP) --
# Flood brake in front of the quote form; the app does the real per-IP/e-mail
# limiting. 10 requests per 10 s leaves room for many customers behind one
# mobile CGNAT address.
resource "cloudflare_ruleset" "anitatortai_ratelimit" {
  zone_id = local.anitatortai_zone_id
  name    = "anitatortai.hu rate limiting"
  kind    = "zone"
  phase   = "http_ratelimit"

  rules = [
    {
      ref         = "throttle_quote_form"
      enabled     = true
      description = "Throttle the quote form (GET + POST /ajanlatkeres) per IP"
      action      = "block"
      expression  = "(http.request.uri.path eq \"/ajanlatkeres\")"

      ratelimit = {
        characteristics     = ["cf.colo.id", "ip.src"]
        period              = 10
        requests_per_period = 10
        mitigation_timeout  = 10
      }
    }
  ]
}
