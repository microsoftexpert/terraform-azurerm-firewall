###############################################################################
# Primary identity
###############################################################################

variable "name" {
  description = <<-EOT
    Name of the Azure Firewall. REQUIRED and FORCE-NEW.

        TWO POSITIONAL RULES, AND THE END SET IS NARROWER THAN THE MIDDLE. The provider's `FirewallName`
        validator is `^[0-9a-zA-Z]([0-9a-zA-Z._-]{0,}[0-9a-zA-Z_])?$`: it must BEGIN with a letter or
        digit, and it must END with a letter, digit or UNDERSCORE. A period or a hyphen is legal in the
        middle and REFUSED at the end -- an asymmetry a character-set check misses entirely, and the reason
        `fw-hub-prod-` fails while `fw-hub-prod` does not.

        FORCE-NEW: renaming destroys and recreates the firewall. That is not a quiet event. The firewall is
        the egress path for everything routed through it, so the replacement window is a window in which
        that traffic has nowhere to go -- and the public IPs, the rule collections and every route table
        pointing at its private address all have to be reconciled around it.

        A FIREWALL IS EXPENSIVE AND BILLED BY THE HOUR WHETHER OR NOT TRAFFIC FLOWS. A replacement is
        therefore also a second firewall's worth of cost for as long as both exist.
  EOT
  type        = string

  validation {
    # TWO POSITIONAL RULES, and the END set is NARROWER than the middle. The provider's regex is
    # `^[0-9a-zA-Z]([0-9a-zA-Z._-]{0,}[0-9a-zA-Z_])?$`: it must BEGIN with a letter or digit, and it
    # must END with a letter, digit or UNDERSCORE -- a period or hyphen is legal in the middle and
    # refused at the end. A character-set check alone misses both.
    condition     = can(regex("^[0-9a-zA-Z]([0-9a-zA-Z._-]*[0-9a-zA-Z_])?$", var.name))
    error_message = "name must begin with a letter or digit and end with a letter, digit or underscore, and may contain only letters, digits, underscores, periods and hyphens. Note the asymmetry: a period or a hyphen is legal in the MIDDLE and refused at the END, while an underscore is legal at the end. This mirrors the provider's own FirewallName validator."
  }
}

###############################################################################
# Required placement
###############################################################################

variable "resource_group_name" {
  description = <<-EOT
    The name of the resource group in which to create the firewall. This module
    does not create the resource group; it consumes an existing one.
    Immutable: changing this forces a new firewall to be created.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9._()-]{1,90}$", var.resource_group_name)) && !can(regex("[.]$", var.resource_group_name))
    error_message = "resource_group_name must be 1-90 characters of alphanumerics, dashes, underscores, periods and parentheses, and MAY NOT END WITH A PERIOD. That last rule is positional rather than character-set, so a charset check alone accepts `rg-firewall.` and the provider refuses it. All three rules live inside commonschema.ResourceGroupName(), invisible in the binary schema."
  }
}

variable "location" {
  description = <<-EOT
    The Azure region for the firewall (for example "eastus", "eastus2",
    "westus2", "centralus"). Also used as the default region for any owned
    firewall policies that do not set their own location.
    Immutable: changing this forces a new firewall to be created.
  EOT
  type        = string
}

variable "sku_name" {
  description = <<-EOT
    Deployment model: `AZFW_VNet` for a firewall in your own virtual network, or
    `AZFW_Hub` for one inside a Virtual WAN secured hub. REQUIRED and FORCE-NEW.

        IT SELECTS WHICH OTHER ARGUMENTS ARE MEANINGFUL, and the two shapes barely overlap. `AZFW_VNet`
        takes `ip_configuration` blocks naming a subnet and public IPs; `AZFW_Hub` takes a `virtual_hub`
        block instead and manages its addressing through the hub. Supplying the wrong pairing produces a
        configuration Azure refuses during the apply rather than a Terraform error.

        FORCE-NEW, AND THERE IS NO MIGRATION PATH. A VNet firewall cannot become a hub firewall or the
        reverse; the change destroys and recreates, which for this resource means an egress outage plus a
        second hourly charge while both exist.

        `AZFW_Hub` REQUIRES A FIREWALL POLICY. Classic rule collections are not available on the hub
        model, so `firewall_policy_id` stops being optional in practice even though the schema keeps it
        optional.
  EOT
  type        = string

  validation {
    condition     = contains(["AZFW_VNet", "AZFW_Hub"], var.sku_name)
    error_message = "sku_name must be one of: AZFW_VNet, AZFW_Hub."
  }
}

###############################################################################
# Optional keystone configuration (secure defaults)
###############################################################################

variable "sku_tier" {
  description = <<-EOT
    Feature tier: `Basic`, `Standard` or `Premium`. REQUIRED, and NOT force-new -- unlike
    `sku_name`.

        THE TIER CAN BE CHANGED IN PLACE, WHICH IS UNUSUAL FOR A FIELD THIS CONSEQUENTIAL. Moving between
        tiers is an update rather than a replacement, so the firewall keeps its addresses and its identity.

        `Premium` IS WHERE THE INSPECTION FEATURES LIVE. TLS inspection, IDPS and URL filtering are Premium
        only; a `Standard` firewall with a policy configured for them will not apply. `Basic` is narrower
        still -- it is throughput-limited and intended for small environments, and it does not support
        every rule feature the other two do.

        THE TIER MUST MATCH THE POLICY'S. A `firewall_policy_id` pointing at a Premium policy cannot be
        attached to a Standard firewall, and the mismatch is reported by Azure during the apply -- neither
        this module nor the provider can see the policy's tier from here.
  EOT
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Standard", "Premium", "Basic"], var.sku_tier)
    error_message = "sku_tier must be one of: Standard, Premium, Basic."
  }
}

variable "threat_intel_mode" {
  description = <<-EOT
    What the firewall does with traffic matching Microsoft's threat-intelligence
    feed: `Off`, `Alert` or `Deny`.

        THE THREE VALUES ARE NOT A SEVERITY DIAL, THEY ARE THREE DIFFERENT OUTCOMES. `Off` disables the
        feed entirely. `Alert` logs the match and LETS THE TRAFFIC THROUGH -- which is the value most
        likely to be mistaken for protection, because the logs fill up and nothing is actually blocked.
        `Deny` is the only one that stops anything.

        IT IS `Computed` IN THE PROVIDER, so leaving it unset does not mean "off": Azure chooses, and the
        effective value appears in state after the first apply rather than in the configuration. If the
        mode matters to you, set it explicitly.

        IT IS INDEPENDENT OF THE RULE COLLECTIONS. Threat intelligence is evaluated separately from your
        network, application and NAT rules, so a `Deny` here can block traffic that every rule you wrote
        permits -- which is the intent, and also the reason an unexplained block is worth checking here
        first.
  EOT
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Off", "Alert", "Deny"], var.threat_intel_mode)
    error_message = "threat_intel_mode must be one of: Off, Alert, Deny."
  }
}

variable "firewall_policy_id" {
  description = <<-EOT
    Resource ID of a Firewall Policy to attach.

        A POLICY AND CLASSIC RULE COLLECTIONS ARE ALTERNATIVES, NOT LAYERS. Attaching a policy is the
        modern model and is required for the `AZFW_Hub` SKU and for every Premium feature; the classic
        `network_rule_collections`, `application_rule_collections` and `nat_rule_collections` on this
        resource are the older model. Configuring both is a configuration whose effective behaviour is not
        what either half describes.

        THE POLICY'S TIER MUST MATCH THE FIREWALL'S. A Premium policy cannot attach to a Standard
        firewall. Neither this module nor the provider can see the policy's tier from an ID, so the
        mismatch is reported by Azure during the apply.

        THE ID IS ANCHORED AT BOTH ENDS by the check below, because a rule-collection-group ID extends the
        same path and would satisfy an unanchored check -- pointing the firewall at a fragment of a policy
        rather than the policy.

        The provider validates the ID's shape with `firewallpolicies.ValidateFirewallPolicyID`, at
        `terraform validate`, with no credentials.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.firewall_policy_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/firewallPolicies/[^/]+$", var.firewall_policy_id))
    error_message = "firewall_policy_id must be a Firewall Policy Resource ID: /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/firewallPolicies/<policy>. The check is anchored at both ends, so a rule-collection-group ID -- which extends the same path -- is refused. Pass the firewall-policy module's `id` output."
  }
}

variable "dns_servers" {
  description = <<-EOT
    Custom DNS resolvers the firewall uses. Each entry is a single IP ADDRESS.

        ADDRESSES, NOT RANGES. The provider's check is `IsIPAddress`, so `10.0.0.0/24` is refused -- ranges
        belong in `private_ip_ranges`, which is a different argument answering a different question.

        SETTING THEM CHANGES WHAT APPLICATION RULES CAN MATCH. FQDN-based rules are resolved by the
        firewall itself, so the resolver it uses decides what a hostname means to it. Pointing it at a
        private resolver is what makes internal FQDNs usable in rules; leaving it on Azure's default means
        internal names do not resolve and the rules quietly never match.

        THEY ARE NOT THE SAME AS `dns_proxy_enabled`. This says which resolvers the firewall asks; the
        proxy flag decides whether the firewall answers DNS on behalf of the workloads behind it. Enabling
        FQDN filtering in network rules requires the proxy, not just these servers.
  EOT
  type        = list(string)
  default     = null

  validation {
    # `IsIPAddress` WANTS AN ADDRESS, NOT A RANGE. The likely mistake is a CIDR, which is detectable
    # exactly; the full address parse is left to the provider, which does it at terraform validate
    # with no credentials.
    # `dns_servers` DEFAULTS TO NULL, not to an empty list, so a bare `for` over it raises on
    # the empty call. Read the variable's `default` before writing any iteration over it.
    condition     = alltrue([for d in(var.dns_servers == null ? [] : var.dns_servers) : !can(regex("/", d))])
    error_message = "Every dns_servers entry must be a single IP ADDRESS, not a CIDR range -- the provider's check is IsIPAddress, so a value like 10.0.0.0/24 is refused. Use private_ip_ranges for ranges; dns_servers names the resolvers themselves."
  }
}

variable "dns_proxy_enabled" {
  description = <<-EOT
    Whether the firewall answers DNS queries on behalf of the networks behind
    it.

        IT IS THE PREREQUISITE FOR FQDN FILTERING IN *NETWORK* RULES. Application rules match hostnames
        without it; network rules can only match an FQDN if the firewall is the resolver, because it needs
        to see the query to correlate the answer with the connection. Writing FQDN network rules without
        this produces rules that never match and report nothing.

        IT IS `Computed`, so leaving it unset does not reliably mean "off" -- Azure chooses, and the
        effective value lands in state after the first apply. Set it explicitly if it matters.

        TURNING IT ON MAKES THE FIREWALL'S PRIVATE IP A DNS SERVER, which the workloads behind it must
        actually be pointed at -- through the virtual network's DNS settings or their own configuration.
        Enabling it here changes nothing on its own; nothing in Terraform reports that the second half was
        never done.
  EOT
  type        = bool
  default     = null
}

variable "private_ip_ranges" {
  description = <<-EOT
    Address ranges the firewall treats as PRIVATE, and therefore does not SNAT.

        EACH ENTRY IS A CIDR, OR THE EXACT LITERAL `IANAPrivateRanges`. The provider's check is
        `Any(IsCIDR, StringInSlice(["IANAPrivateRanges"]))`, and the keyword is CASE-SENSITIVE -- its
        `StringInSlice` is called with ignoreCase false, so `ianaprivateranges` is refused. A bare IP
        address with no prefix length is not a CIDR and is refused too.

        THIS ARGUMENT DECIDES WHEN SOURCE ADDRESSES ARE REWRITTEN, which is a routing decision rather than
        a security one. Traffic to a destination INSIDE these ranges keeps its source address; traffic to
        anything else is SNATed to the firewall's public IP. Get it wrong and on-premises systems see the
        firewall's address instead of the originating host, which breaks anything doing source-based
        authorisation or logging.

        THE DEFAULT BEHAVIOUR IS `IANAPrivateRanges`, meaning RFC 1918 space. Overriding it is what you do
        when your private addressing does not follow RFC 1918 -- and setting an explicit list REPLACES that
        default rather than adding to it.
  EOT
  type        = set(string)
  default     = null

  validation {
    # `Any(IsCIDR, StringInSlice(["IANAPrivateRanges"]))` - a CIDR, or that ONE literal keyword. The
    # keyword is case-sensitive: the provider's StringInSlice is called with ignoreCase false.
    condition = alltrue([
      for r in(var.private_ip_ranges == null ? [] : var.private_ip_ranges) :
      r == "IANAPrivateRanges" || can(regex("^[0-9a-fA-F.:]+/[0-9]{1,3}$", r))
    ])
    error_message = "Every private_ip_ranges entry must be a CIDR (for example 10.0.0.0/8) or the exact literal \"IANAPrivateRanges\". The keyword is case-sensitive -- the provider's check is StringInSlice with ignoreCase false, so \"ianaprivateranges\" is refused. A bare IP address with no prefix length is not a CIDR and is refused too."
  }
}

variable "zones" {
  description = <<-EOT
    Availability zones to spread the firewall across.

        ZONES ARE FORCE-NEW, through `commonschema.ZonesMultipleOptionalForceNew()` rather than this
        resource's own schema -- so the fact does not appear in a `ForceNew` grep of the resource file.
        Adding or removing a zone destroys and recreates the firewall, which for this resource is an egress
        outage.

        AN EMPTY LIST IS NOT THE SAME AS THREE ZONES. Omitting zones gives a firewall in a single,
        unspecified zone; there is no automatic spreading, and no error or warning marks the difference.
        Zone redundancy on a firewall is opt-in and has to be decided before the first apply because of the
        force-new.

        NOT EVERY REGION HAS ZONES, and neither this module nor the provider knows which do. A zone list in
        a region without them is refused by Azure during the apply. This module does not validate the
        values against a list, because availability changes over time and a closed set would refuse a
        region that had since gained zones -- and a failed `validation {}` blocks `terraform destroy` as
        well as apply.
  EOT
  type        = set(string)
  default     = null
}

variable "ip_configuration" {
  description = <<-EOT
    IP configuration blocks for a VNet-model firewall: the subnet it sits in and
    the public IPs it uses.

        THE SUBNET MUST BE NAMED EXACTLY `AzureFirewallSubnet`. Azure fixes the name; it cannot be chosen,
        and a correctly sized, correctly routed subnet called anything else is refused. The provider parses
        the ID and compares the name, at `terraform validate`, with no credentials. This is the single most
        common reason a firewall fails to deploy.

        EXACTLY ONE BLOCK MAY CARRY A `subnet_id` -- not zero, and not two. Additional blocks exist to
        attach further public IPs and must leave `subnet_id` unset. The provider counts them across all
        blocks and raises the failure during the APPLY, so without the check here it arrives after validate
        and plan have both passed.

        THE SUBNET MUST BE AT LEAST A /26, and neither this module nor the provider checks it -- only Azure
        does, during the apply. A /27 that looks generous is refused.

        THE PUBLIC IPs MUST BE STANDARD SKU AND STATIC. A Basic or dynamic public IP is rejected by Azure,
        again at apply, and the failure names the IP rather than this block.
  EOT
  type = list(object({
    name                 = string
    subnet_id            = optional(string)
    public_ip_address_id = optional(string)
  }))
  default = []

  validation {
    # THE SUBNET NAME IS FIXED BY AZURE AND CANNOT BE CHOSEN. The provider parses the ID and compares
    # the name to the literal `AzureFirewallSubnet`, so a correctly sized, correctly routed subnet
    # called anything else is refused. This is a schema ValidateFunc: it fires at `terraform validate`
    # with NO credentials.
    condition = alltrue([
      for c in var.ip_configuration :
      c.subnet_id == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/virtualNetworks/[^/]+/subnets/AzureFirewallSubnet$", c.subnet_id))
    ])
    error_message = "Every ip_configuration[*].subnet_id must reference a subnet named EXACTLY \"AzureFirewallSubnet\" -- Azure fixes the name and it cannot be chosen. The full form is /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/AzureFirewallSubnet. This is the most common reason a firewall fails to deploy, and the provider enforces it at terraform validate with no credentials."
  }

  validation {
    # EXACTLY ONE, NOT AT LEAST ONE. The provider counts subnet_id across every block and refuses both
    # zero and two, during the APPLY.
    condition     = length(var.ip_configuration) == 0 ? true : length([for c in var.ip_configuration : c if c.subnet_id != null]) == 1
    error_message = "Exactly ONE ip_configuration block may carry a subnet_id -- not zero, and not two. Additional blocks exist to attach further public IPs and must leave subnet_id unset. The provider counts them across all blocks and raises this during the apply, so without this check it arrives after validate and plan have both passed."
  }
}

variable "management_ip_configuration" {
  description = <<-EOT
    Dedicated management IP configuration, which enables forced
    tunnelling -- routing all egress through an on-premises next hop or a network virtual appliance.
    FORCE-NEW.

        ITS SUBNET MUST BE NAMED EXACTLY `AzureFirewallManagementSubnet` -- a DIFFERENT fixed name from the
        data-plane subnet's, and both subnets are required when this block is used. The provider enforces
        the name at `terraform validate` with no credentials, and the two names being similar is precisely
        why they get swapped.

        ITS `name` MUST DIFFER FROM EVERY `ip_configuration[*].name`. The provider raises that during the
        apply; this module checks it at plan, and the check is placed on this variable because two
        variables validating each other is a dependency cycle Terraform rejects outright.

        FORCE-NEW: adding, removing or repointing this block destroys and recreates the firewall. Forced
        tunnelling is therefore a decision made before the first apply, not one retrofitted afterwards.

        IT EXISTS SO THE FIREWALL CAN STILL REACH AZURE'S CONTROL PLANE when your own routes send
        everything else elsewhere. Without it, forced tunnelling would cut the firewall off from the
        service that manages it.
  EOT
  type = object({
    name                 = string
    subnet_id            = string
    public_ip_address_id = string
  })
  default = null

  validation {
    condition     = var.management_ip_configuration == null ? true : can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]Network/virtualNetworks/[^/]+/subnets/AzureFirewallManagementSubnet$", var.management_ip_configuration.subnet_id))
    error_message = "management_ip_configuration.subnet_id must reference a subnet named EXACTLY \"AzureFirewallManagementSubnet\" -- a DIFFERENT fixed name from the data-plane subnet's, and both are required when forced tunnelling is used. The provider enforces it at terraform validate with no credentials."
  }

  validation {
    # A CROSS-FIELD RULE PLACED HERE rather than on ip_configuration, because a validation may
    # reference only its own variable one-directionally and two variables checking each other is a
    # cycle Terraform rejects outright.
    condition = var.management_ip_configuration == null ? true : !contains(
      [for c in var.ip_configuration : c.name], var.management_ip_configuration.name
    )
    error_message = "management_ip_configuration.name must differ from every ip_configuration[*].name. The provider raises this during the apply, after validate and plan have both passed. This check is placed on management_ip_configuration and names the other field, because two variables validating each other is a dependency cycle."
  }
}

variable "virtual_hub" {
  description = <<-EOT
    Virtual WAN secured-hub placement for the AZFW_Hub SKU. Defaults to null
    (VNet deployment). When set, firewall_policy_id is required.
      virtual_hub_id  = ID of the Virtual Hub the firewall resides in.
      public_ip_count = number of public IPs to allocate for the hub firewall.
  EOT
  type = object({
    virtual_hub_id  = string
    public_ip_count = optional(number)
  })
  default = null
}

###############################################################################
# Owned children — classic rule collections (for firewalls without a policy)
###############################################################################

variable "network_rule_collections" {
  description = <<-EOT
    Keyed map of classic network rule collections attached directly to this
    firewall. Use these only when firewall_policy_id is null. Keys are stable
    identifiers used for for_each.
      priority = 100-65000; lower numbers evaluate first.
      action   = "Allow" | "Deny".
      rules[*] = { name, description?, source_addresses?, source_ip_groups?,
                   destination_addresses?, destination_ports (required),
                   destination_fqdns?, destination_ip_groups?,
                   protocols (required, e.g. ["TCP","UDP","ICMP","Any"]) }.
  EOT
  type = map(object({
    name     = string
    priority = number
    action   = string
    rules = list(object({
      name                  = string
      description           = optional(string)
      source_addresses      = optional(list(string))
      source_ip_groups      = optional(list(string))
      destination_addresses = optional(list(string))
      destination_ports     = list(string)
      destination_fqdns     = optional(list(string))
      destination_ip_groups = optional(list(string))
      protocols             = list(string)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for c in var.network_rule_collections : contains(["Allow", "Deny"], c.action)])
    error_message = "Each network_rule_collections action must be one of: Allow, Deny."
  }
}

variable "application_rule_collections" {
  description = <<-EOT
    Keyed map of classic application rule collections attached directly to this
    firewall. Use these only when firewall_policy_id is null. Keys are stable
    identifiers used for for_each.
      priority   = 100-65000; lower numbers evaluate first.
      action     = "Allow" | "Deny".
      rules[*]   = { name, description?, source_addresses?, source_ip_groups?,
                     fqdn_tags?, target_fqdns?, protocol[*] }.
      protocol[*] = { type = "Http" | "Https" | "Mssql", port }.
  EOT
  type = map(object({
    name     = string
    priority = number
    action   = string
    rules = list(object({
      name             = string
      description      = optional(string)
      source_addresses = optional(list(string))
      source_ip_groups = optional(list(string))
      fqdn_tags        = optional(list(string))
      target_fqdns     = optional(list(string))
      protocol = optional(list(object({
        type = string
        port = number
      })), [])
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for c in var.application_rule_collections : contains(["Allow", "Deny"], c.action)])
    error_message = "Each application_rule_collections action must be one of: Allow, Deny."
  }
}

variable "nat_rule_collections" {
  description = <<-EOT
    Keyed map of classic DNAT/SNAT rule collections attached directly to this
    firewall. Use these only when firewall_policy_id is null. Keys are stable
    identifiers used for for_each.
      priority = 100-65000; lower numbers evaluate first.
      action   = "Dnat" | "Snat".
      rules[*] = { name, description?, source_addresses?, source_ip_groups?,
                   destination_addresses (required), destination_ports (required),
                   protocols (required), translated_address (required),
                   translated_port (required) }.
  EOT
  type = map(object({
    name     = string
    priority = number
    action   = string
    rules = list(object({
      name                  = string
      description           = optional(string)
      source_addresses      = optional(list(string))
      source_ip_groups      = optional(list(string))
      destination_addresses = list(string)
      destination_ports     = list(string)
      protocols             = list(string)
      translated_address    = string
      translated_port       = string
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for c in var.nat_rule_collections : contains(["Dnat", "Snat"], c.action)])
    error_message = "Each nat_rule_collections action must be one of: Dnat, Snat."
  }
}

###############################################################################
# Owned children — firewall policies + rule collection groups
###############################################################################

variable "firewall_policies" {
  description = <<-EOT
    Keyed map of firewall policies owned by this module. Keys are stable
    identifiers used for for_each and by firewall_policy_rule_collection_groups
    (via policy_key). Secure defaults: threat_intelligence_mode = "Deny" and
    sku = "Standard". Select sku = "Premium" to enable IDPS and TLS inspection.
      location / resource_group_name  = default to the firewall's when omitted.
      sku                             = "Standard" | "Premium" | "Basic" (force-new).
      threat_intelligence_mode        = "Off" | "Alert" | "Deny".
      base_policy_id                  = parent policy for inheritance.
      dns                             = { proxy_enabled?, servers? }.
      identity                        = { type = "UserAssigned", identity_ids }.
      intrusion_detection             = { mode, private_ranges?,
                                          signature_overrides[*], traffic_bypass[*] }
                                          (Premium only).
      tls_certificate                 = { name, key_vault_secret_id } (Premium only;
                                          provision the secret out of band).
      threat_intelligence_allowlist   = { fqdns?, ip_addresses? }.
      insights                        = diagnostics-to-workspace configuration.
      explicit_proxy                  = explicit proxy listener configuration.
  EOT
  type = map(object({
    name                              = string
    location                          = optional(string)
    resource_group_name               = optional(string)
    sku                               = optional(string, "Standard")
    threat_intelligence_mode          = optional(string, "Deny")
    base_policy_id                    = optional(string)
    private_ip_ranges                 = optional(list(string))
    auto_learn_private_ranges_enabled = optional(bool)
    sql_redirect_allowed              = optional(bool)
    tags                              = optional(map(string))

    dns = optional(object({
      proxy_enabled = optional(bool)
      servers       = optional(list(string))
    }))

    identity = optional(object({
      type         = string
      identity_ids = optional(list(string))
    }))

    intrusion_detection = optional(object({
      mode           = optional(string)
      private_ranges = optional(list(string))
      signature_overrides = optional(list(object({
        id    = optional(string)
        state = optional(string)
      })), [])
      traffic_bypass = optional(list(object({
        name                  = string
        protocol              = string
        description           = optional(string)
        source_addresses      = optional(list(string))
        source_ip_groups      = optional(list(string))
        destination_addresses = optional(list(string))
        destination_ports     = optional(list(string))
        destination_ip_groups = optional(list(string))
      })), [])
    }))

    threat_intelligence_allowlist = optional(object({
      fqdns        = optional(list(string))
      ip_addresses = optional(list(string))
    }))

    tls_certificate = optional(object({
      name                = string
      key_vault_secret_id = string
    }))

    explicit_proxy = optional(object({
      enabled         = optional(bool)
      http_port       = optional(number)
      https_port      = optional(number)
      enable_pac_file = optional(bool)
      pac_file_port   = optional(number)
      pac_file        = optional(string)
    }))

    insights = optional(object({
      enabled                            = bool
      default_log_analytics_workspace_id = string
      retention_in_days                  = optional(number)
      log_analytics_workspace = optional(list(object({
        id                = string
        firewall_location = string
      })), [])
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for p in var.firewall_policies : contains(["Standard", "Premium", "Basic"], p.sku)])
    error_message = "Each firewall_policies sku must be one of: Standard, Premium, Basic."
  }

  validation {
    condition     = alltrue([for p in var.firewall_policies : contains(["Off", "Alert", "Deny"], p.threat_intelligence_mode)])
    error_message = "Each firewall_policies threat_intelligence_mode must be one of: Off, Alert, Deny."
  }
}

variable "firewall_policy_rule_collection_groups" {
  description = <<-EOT
    Keyed map of rule collection groups attached to a firewall policy. Keys are
    stable identifiers used for for_each. Target a policy owned by this module
    with policy_key (references a key in firewall_policies), or an external
    policy with firewall_policy_id. Immutable: changing the target policy forces
    replacement.
      priority                    = 100-65000; lower numbers evaluate first.
      network_rule_collection[*]  = { name, priority, action ("Allow"/"Deny"),
                                      rule[*] }.
      application_rule_collection[*] = { name, priority, action ("Allow"/"Deny"),
                                      rule[*] }.
      nat_rule_collection[*]      = { name, priority, action ("Dnat"), rule[*] }.
  EOT
  type = map(object({
    name               = string
    priority           = number
    policy_key         = optional(string)
    firewall_policy_id = optional(string)

    network_rule_collection = optional(list(object({
      name     = string
      priority = number
      action   = string
      rule = list(object({
        name                  = string
        protocols             = list(string)
        destination_ports     = list(string)
        description           = optional(string)
        source_addresses      = optional(list(string))
        source_ip_groups      = optional(list(string))
        destination_addresses = optional(list(string))
        destination_fqdns     = optional(list(string))
        destination_ip_groups = optional(list(string))
      }))
    })), [])

    application_rule_collection = optional(list(object({
      name     = string
      priority = number
      action   = string
      rule = list(object({
        name                  = string
        description           = optional(string)
        source_addresses      = optional(list(string))
        source_ip_groups      = optional(list(string))
        destination_addresses = optional(list(string))
        destination_fqdns     = optional(list(string))
        destination_fqdn_tags = optional(list(string))
        destination_urls      = optional(list(string))
        web_categories        = optional(list(string))
        terminate_tls         = optional(bool)
        protocols = optional(list(object({
          type = string
          port = number
        })), [])
        http_headers = optional(list(object({
          name  = string
          value = string
        })), [])
      }))
    })), [])

    nat_rule_collection = optional(list(object({
      name     = string
      priority = number
      action   = string
      rule = list(object({
        name                = string
        protocols           = list(string)
        translated_port     = number
        description         = optional(string)
        source_addresses    = optional(list(string))
        source_ip_groups    = optional(list(string))
        destination_address = optional(string)
        destination_ports   = optional(list(string))
        translated_address  = optional(string)
        translated_fqdn     = optional(string)
      }))
    })), [])
  }))
  default = {}
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
  description = "Tags to apply to the firewall and any owned firewall policies."
  type        = map(string)
  default     = {}
}

variable "timeouts" {
  description = <<-EOT
    Optional create/read/update/delete timeouts (for example "60m"). Applied to
    the firewall keystone; Azure Firewall provisioning can take considerable
    time, so generous create/delete values are common.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
