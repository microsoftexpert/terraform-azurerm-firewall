###############################################################################
# Keystone — Azure Firewall
###############################################################################

resource "azurerm_firewall" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = var.sku_name
  sku_tier            = var.sku_tier

  threat_intel_mode  = var.threat_intel_mode
  firewall_policy_id = var.firewall_policy_id
  dns_servers        = var.dns_servers
  dns_proxy_enabled  = var.dns_proxy_enabled
  private_ip_ranges  = var.private_ip_ranges
  zones              = var.zones

  dynamic "ip_configuration" {
    for_each = var.ip_configuration
    content {
      name                 = ip_configuration.value.name
      subnet_id            = try(ip_configuration.value.subnet_id, null)
      public_ip_address_id = try(ip_configuration.value.public_ip_address_id, null)
    }
  }

  dynamic "management_ip_configuration" {
    for_each = var.management_ip_configuration != null ? [var.management_ip_configuration] : []
    content {
      name                 = management_ip_configuration.value.name
      subnet_id            = management_ip_configuration.value.subnet_id
      public_ip_address_id = management_ip_configuration.value.public_ip_address_id
    }
  }

  dynamic "virtual_hub" {
    for_each = var.virtual_hub != null ? [var.virtual_hub] : []
    content {
      virtual_hub_id  = virtual_hub.value.virtual_hub_id
      public_ip_count = try(virtual_hub.value.public_ip_count, null)
    }
  }

  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}

###############################################################################
# Owned children — classic rule collections (policy-less firewalls)
###############################################################################

resource "azurerm_firewall_network_rule_collection" "this" {
  for_each = var.network_rule_collections

  name                = each.value.name
  azure_firewall_name = azurerm_firewall.this.name
  resource_group_name = var.resource_group_name
  priority            = each.value.priority
  action              = each.value.action

  dynamic "rule" {
    for_each = each.value.rules
    content {
      name                  = rule.value.name
      description           = try(rule.value.description, null)
      source_addresses      = try(rule.value.source_addresses, null)
      source_ip_groups      = try(rule.value.source_ip_groups, null)
      destination_addresses = try(rule.value.destination_addresses, null)
      destination_ports     = rule.value.destination_ports
      destination_fqdns     = try(rule.value.destination_fqdns, null)
      destination_ip_groups = try(rule.value.destination_ip_groups, null)
      protocols             = rule.value.protocols
    }
  }
}

resource "azurerm_firewall_application_rule_collection" "this" {
  for_each = var.application_rule_collections

  name                = each.value.name
  azure_firewall_name = azurerm_firewall.this.name
  resource_group_name = var.resource_group_name
  priority            = each.value.priority
  action              = each.value.action

  dynamic "rule" {
    for_each = each.value.rules
    content {
      name             = rule.value.name
      description      = try(rule.value.description, null)
      source_addresses = try(rule.value.source_addresses, null)
      source_ip_groups = try(rule.value.source_ip_groups, null)
      fqdn_tags        = try(rule.value.fqdn_tags, null)
      target_fqdns     = try(rule.value.target_fqdns, null)

      dynamic "protocol" {
        for_each = try(rule.value.protocol, [])
        content {
          type = protocol.value.type
          port = protocol.value.port
        }
      }
    }
  }
}

resource "azurerm_firewall_nat_rule_collection" "this" {
  for_each = var.nat_rule_collections

  name                = each.value.name
  azure_firewall_name = azurerm_firewall.this.name
  resource_group_name = var.resource_group_name
  priority            = each.value.priority
  action              = each.value.action

  dynamic "rule" {
    for_each = each.value.rules
    content {
      name                  = rule.value.name
      description           = try(rule.value.description, null)
      source_addresses      = try(rule.value.source_addresses, null)
      source_ip_groups      = try(rule.value.source_ip_groups, null)
      destination_addresses = rule.value.destination_addresses
      destination_ports     = rule.value.destination_ports
      protocols             = rule.value.protocols
      translated_address    = rule.value.translated_address
      translated_port       = rule.value.translated_port
    }
  }
}

###############################################################################
# Owned children — firewall policies
###############################################################################

resource "azurerm_firewall_policy" "this" {
  for_each = var.firewall_policies

  name                = each.value.name
  resource_group_name = each.value.resource_group_name != null ? each.value.resource_group_name : var.resource_group_name
  location            = each.value.location != null ? each.value.location : var.location
  sku                 = each.value.sku

  threat_intelligence_mode          = each.value.threat_intelligence_mode
  base_policy_id                    = try(each.value.base_policy_id, null)
  private_ip_ranges                 = try(each.value.private_ip_ranges, null)
  auto_learn_private_ranges_enabled = try(each.value.auto_learn_private_ranges_enabled, null)
  sql_redirect_allowed              = try(each.value.sql_redirect_allowed, null)

  dynamic "dns" {
    for_each = try(each.value.dns, null) != null ? [each.value.dns] : []
    content {
      proxy_enabled = try(dns.value.proxy_enabled, null)
      servers       = try(dns.value.servers, null)
    }
  }

  dynamic "identity" {
    for_each = try(each.value.identity, null) != null ? [each.value.identity] : []
    content {
      type         = identity.value.type
      identity_ids = try(identity.value.identity_ids, null)
    }
  }

  dynamic "intrusion_detection" {
    for_each = try(each.value.intrusion_detection, null) != null ? [each.value.intrusion_detection] : []
    content {
      mode           = try(intrusion_detection.value.mode, null)
      private_ranges = try(intrusion_detection.value.private_ranges, null)

      dynamic "signature_overrides" {
        for_each = try(intrusion_detection.value.signature_overrides, [])
        content {
          id    = try(signature_overrides.value.id, null)
          state = try(signature_overrides.value.state, null)
        }
      }

      dynamic "traffic_bypass" {
        for_each = try(intrusion_detection.value.traffic_bypass, [])
        content {
          name                  = traffic_bypass.value.name
          protocol              = traffic_bypass.value.protocol
          description           = try(traffic_bypass.value.description, null)
          source_addresses      = try(traffic_bypass.value.source_addresses, null)
          source_ip_groups      = try(traffic_bypass.value.source_ip_groups, null)
          destination_addresses = try(traffic_bypass.value.destination_addresses, null)
          destination_ports     = try(traffic_bypass.value.destination_ports, null)
          destination_ip_groups = try(traffic_bypass.value.destination_ip_groups, null)
        }
      }
    }
  }

  dynamic "threat_intelligence_allowlist" {
    for_each = try(each.value.threat_intelligence_allowlist, null) != null ? [each.value.threat_intelligence_allowlist] : []
    content {
      fqdns        = try(threat_intelligence_allowlist.value.fqdns, null)
      ip_addresses = try(threat_intelligence_allowlist.value.ip_addresses, null)
    }
  }

  dynamic "tls_certificate" {
    for_each = try(each.value.tls_certificate, null) != null ? [each.value.tls_certificate] : []
    content {
      name                = tls_certificate.value.name
      key_vault_secret_id = tls_certificate.value.key_vault_secret_id
    }
  }

  dynamic "explicit_proxy" {
    for_each = try(each.value.explicit_proxy, null) != null ? [each.value.explicit_proxy] : []
    content {
      enabled         = try(explicit_proxy.value.enabled, null)
      http_port       = try(explicit_proxy.value.http_port, null)
      https_port      = try(explicit_proxy.value.https_port, null)
      enable_pac_file = try(explicit_proxy.value.enable_pac_file, null)
      pac_file_port   = try(explicit_proxy.value.pac_file_port, null)
      pac_file        = try(explicit_proxy.value.pac_file, null)
    }
  }

  dynamic "insights" {
    for_each = try(each.value.insights, null) != null ? [each.value.insights] : []
    content {
      enabled                            = insights.value.enabled
      default_log_analytics_workspace_id = insights.value.default_log_analytics_workspace_id
      retention_in_days                  = try(insights.value.retention_in_days, null)

      dynamic "log_analytics_workspace" {
        for_each = try(insights.value.log_analytics_workspace, [])
        content {
          id                = log_analytics_workspace.value.id
          firewall_location = log_analytics_workspace.value.firewall_location
        }
      }
    }
  }

  tags = try(each.value.tags, null) != null ? each.value.tags : var.tags
}

###############################################################################
# Owned children — firewall policy rule collection groups
###############################################################################

resource "azurerm_firewall_policy_rule_collection_group" "this" {
  for_each = var.firewall_policy_rule_collection_groups

  name               = each.value.name
  priority           = each.value.priority
  firewall_policy_id = try(azurerm_firewall_policy.this[each.value.policy_key].id, each.value.firewall_policy_id)

  dynamic "network_rule_collection" {
    for_each = try(each.value.network_rule_collection, [])
    content {
      name     = network_rule_collection.value.name
      priority = network_rule_collection.value.priority
      action   = network_rule_collection.value.action

      dynamic "rule" {
        for_each = network_rule_collection.value.rule
        content {
          name                  = rule.value.name
          protocols             = rule.value.protocols
          destination_ports     = rule.value.destination_ports
          description           = try(rule.value.description, null)
          source_addresses      = try(rule.value.source_addresses, null)
          source_ip_groups      = try(rule.value.source_ip_groups, null)
          destination_addresses = try(rule.value.destination_addresses, null)
          destination_fqdns     = try(rule.value.destination_fqdns, null)
          destination_ip_groups = try(rule.value.destination_ip_groups, null)
        }
      }
    }
  }

  dynamic "application_rule_collection" {
    for_each = try(each.value.application_rule_collection, [])
    content {
      name     = application_rule_collection.value.name
      priority = application_rule_collection.value.priority
      action   = application_rule_collection.value.action

      dynamic "rule" {
        for_each = application_rule_collection.value.rule
        content {
          name                  = rule.value.name
          description           = try(rule.value.description, null)
          source_addresses      = try(rule.value.source_addresses, null)
          source_ip_groups      = try(rule.value.source_ip_groups, null)
          destination_addresses = try(rule.value.destination_addresses, null)
          destination_fqdns     = try(rule.value.destination_fqdns, null)
          destination_fqdn_tags = try(rule.value.destination_fqdn_tags, null)
          destination_urls      = try(rule.value.destination_urls, null)
          web_categories        = try(rule.value.web_categories, null)
          terminate_tls         = try(rule.value.terminate_tls, null)

          dynamic "protocols" {
            for_each = try(rule.value.protocols, [])
            content {
              type = protocols.value.type
              port = protocols.value.port
            }
          }

          dynamic "http_headers" {
            for_each = try(rule.value.http_headers, [])
            content {
              name  = http_headers.value.name
              value = http_headers.value.value
            }
          }
        }
      }
    }
  }

  dynamic "nat_rule_collection" {
    for_each = try(each.value.nat_rule_collection, [])
    content {
      name     = nat_rule_collection.value.name
      priority = nat_rule_collection.value.priority
      action   = nat_rule_collection.value.action

      dynamic "rule" {
        for_each = nat_rule_collection.value.rule
        content {
          name                = rule.value.name
          protocols           = rule.value.protocols
          translated_port     = rule.value.translated_port
          description         = try(rule.value.description, null)
          source_addresses    = try(rule.value.source_addresses, null)
          source_ip_groups    = try(rule.value.source_ip_groups, null)
          destination_address = try(rule.value.destination_address, null)
          destination_ports   = try(rule.value.destination_ports, null)
          translated_address  = try(rule.value.translated_address, null)
          translated_fqdn     = try(rule.value.translated_fqdn, null)
        }
      }
    }
  }
}
