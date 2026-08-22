# ☁️ Azure **Firewall** Terraform Module

> A composite module for a hardened Azure Firewall — the keystone `azurerm_firewall` plus its classic rule collections and the firewall-policy model (policies and rule collection groups) — targeting `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform)](https://developer.hashicorp.com/terraform)
[![azurerm](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![Type](https://img.shields.io/badge/type-composite-8957E5)](#)
[![Resources](https://img.shields.io/badge/resources-6-2E7D32)](#)

## 🧩 Overview

This module provisions and governs an Azure Firewall as a single owned unit:

- 🔥 A keystone **`azurerm_firewall`** in either the `AZFW_VNet` (virtual-network) or `AZFW_Hub` (Virtual WAN secured-hub) deployment model.
- 🧱 Classic **network**, **application**, and **NAT** rule collections attached directly to the firewall, keyed for stable `for_each`.
- 📜 The modern **firewall-policy** model — one or more `azurerm_firewall_policy` records (with IDPS, TLS inspection, DNS proxy, threat-intel allowlists, insights) plus `azurerm_firewall_policy_rule_collection_group` records that a policy owns.
- 🛡️ Threat-intelligence filtering set to **block** by default, availability-zone spreading, forced-tunneling support, and a DNS-proxy path for FQDN filtering.
- 🔗 Clean composition seams: the resource group, subnets, public IPs, route tables, diagnostics, and RBAC are consumed or composed by `id`, never invented here.

> 💡 **Why it matters:** the firewall is the central egress and inspection choke point for a landing zone. Getting its secure defaults right — actively denying known-malicious traffic, requiring the correctly named subnets, and keeping rule records individually addressable — is what lets a platform team route every spoke through it with confidence and evolve rules without churning the whole deployment.

## ❤️ Support this project

If this module saves you time, please consider supporting its ongoing maintenance:

- ⭐ **Star** the repository on GitHub.
- 🤝 **Connect** on LinkedIn: [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee**: [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

## 🗺️ Where this fits in the family

```mermaid
graph TD
  RG["terraform-azurerm-resource-group"]
  VNET["terraform-azurerm-virtual-network<br/>AzureFirewallSubnet"]
  PIP["terraform-azurerm-public-ip"]
  FW["terraform-azurerm-firewall<br/>(this module)"]
  POL["azurerm_firewall_policy<br/>(owned child)"]
  RT["terraform-azurerm-route-table"]
  DIAG["terraform-azurerm-monitor-diagnostic-setting"]
  SPOKE["Spoke workloads / protected subnets"]

  RG -->|"resource_group_name"| FW
  VNET -->|"AzureFirewallSubnet id"| FW
  PIP -->|"public_ip_address_id"| FW
  FW -->|"owns"| POL
  FW -->|"private_ip as UDR next hop"| RT
  RT -->|"0.0.0.0/0 forced egress"| SPOKE
  FW -->|"id"| DIAG

  classDef me fill:#0078D4,stroke:#004578,color:#ffffff;
  classDef target fill:#004578,stroke:#002b47,color:#ffffff;
  classDef sib fill:#eef3f8,stroke:#b7c6d6,color:#1b2733;
  class FW me;
  class POL target;
  class RG,VNET,PIP,RT,DIAG,SPOKE sib;
```

## 🧬 What this module builds

```mermaid
graph LR
  I1["ip_configuration<br/>subnet_id + public_ip"]
  I2["firewall_policy_id"]
  I3["sku_name / sku_tier<br/>threat_intel_mode"]

  subgraph MOD["terraform-azurerm-firewall"]
    FW["azurerm_firewall.this<br/>keystone"]
    NRC["azurerm_firewall_network_rule_collection<br/>for_each"]
    ARC["azurerm_firewall_application_rule_collection<br/>for_each"]
    NAT["azurerm_firewall_nat_rule_collection<br/>for_each"]
    POL["azurerm_firewall_policy<br/>for_each"]
    RCG["azurerm_firewall_policy_rule_collection_group<br/>for_each"]
  end

  O1["id / name"]
  O2["private_ip_address"]
  O3["rule_collection_ids<br/>firewall_policy_ids"]

  I1 --> FW
  I2 --> FW
  I3 --> FW
  FW -->|"azure_firewall_name"| NRC
  FW -->|"azure_firewall_name"| ARC
  FW -->|"azure_firewall_name"| NAT
  FW -->|"owns"| POL
  POL -->|"firewall_policy_id"| RCG
  FW --> O1
  FW --> O2
  NRC --> O3
  POL --> O3

  classDef key fill:#004578,stroke:#002b47,color:#ffffff;
  classDef sib fill:#eef3f8,stroke:#b7c6d6,color:#1b2733;
  class FW key;
  class NRC,ARC,NAT,POL,RCG sib;
  class I1,I2,I3,O1,O2,O3 sib;
  style MOD fill:#0078D4,stroke:#004578,color:#ffffff;
```

**Resource inventory (6):**

| Resource | Role | Cardinality |
|---|---|---|
| `azurerm_firewall.this` | Keystone firewall | single |
| `azurerm_firewall_network_rule_collection.this` | Classic L3/L4 rules | `for_each` |
| `azurerm_firewall_application_rule_collection.this` | Classic L7/FQDN rules | `for_each` |
| `azurerm_firewall_nat_rule_collection.this` | Classic DNAT/SNAT rules | `for_each` |
| `azurerm_firewall_policy.this` | Firewall policy (IDPS/TLS/DNS) | `for_each` |
| `azurerm_firewall_policy_rule_collection_group.this` | Policy rule collection group | `for_each` |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform floor | `>= 1.12.0` |
| Provider | `hashicorp/azurerm` pinned `~> 4.0` |
| Provider block | **None** — the caller configures `provider "azurerm" { features {} }`, auth, and subscription |

**Schema notes that bite** (verified against the live provider schema):

- Changing `name`, `resource_group_name`, `location`, or `sku_name` (`AZFW_VNet` / `AZFW_Hub`) forces a new firewall.
- Changing `zones` forces a new firewall, and zones require an AZ-enabled region.
- Adding, removing, or changing the `subnet_id` of `management_ip_configuration` forces a new firewall (it toggles forced-tunneling mode).
- `sku_tier` (`Standard` / `Premium` / `Basic`) is updatable in place — **not** force-new — but only `Premium` supports IDPS and TLS inspection.
- On `azurerm_firewall_policy`, `name`, `resource_group_name`, `location`, and `sku` are force-new.
- On `azurerm_firewall_policy_rule_collection_group`, `name` and `firewall_policy_id` are force-new.
- A firewall uses **either** `firewall_policy_id` **or** classic rule collections, never both simultaneously.

## 🔑 Required Azure RBAC Roles / Permissions

- `Network Contributor` on the target resource group (create/update the firewall, policies, and rule records), **or** a custom role with `Microsoft.Network/azureFirewalls/*`, `Microsoft.Network/firewallPolicies/*`, and `Microsoft.Network/firewallPolicies/ruleCollectionGroups/*`, scoped to the resource group.
- When a firewall policy attaches a user-assigned identity or a Key Vault TLS certificate, the caller additionally needs to reference those resources (for example `Managed Identity Operator` on the identity and a Key Vault access grant on the certificate secret).

## Azure Prerequisites

- An existing resource group in a supported US Azure region.
- The `Microsoft.Network` resource provider registered on the target subscription.
- For the `AZFW_VNet` SKU: a virtual network containing a subnet named exactly **`AzureFirewallSubnet`** (and, for forced tunneling, a subnet named exactly **`AzureFirewallManagementSubnet`**), plus one or more Standard SKU public IP addresses.
- For the `AZFW_Hub` SKU: an existing Virtual WAN secured hub and a firewall policy to attach.
- The caller configures the `provider "azurerm" { features {} }` block, auth, and subscription; the module declares none of these.

## 📁 Module Structure

```text
terraform-azurerm-firewall/
├── providers.tf   # required_version >= 1.12.0; azurerm ~> 4.0; no provider block
├── variables.tf   # deeply-typed object() schemas + tags/timeouts tail
├── main.tf        # keystone azurerm_firewall.this + for_each children; dynamic + try()
├── outputs.tf     # id first, then name, private IPs, then child ID maps
├── README.md      # this document
├── SCOPE.md       # the cross-module contract
├── LICENSE        # MIT, Copyright (c) 2026 Casey Wood
└── .gitignore     # canonical library ignore set
```

## ⚙️ Quick Start

The smallest real call — a Standard `AZFW_VNet` firewall with hardened defaults:

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-hub-prod"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id # subnet named "AzureFirewallSubnet"
    public_ip_address_id = var.firewall_public_ip_id    # Standard SKU public IP
  }]

  tags = { environment = "prod", workload = "network-hub" }
}
```

> ℹ️ The caller configures the provider, authentication, and the mandatory `features {}` block in the root module. This module never declares a `provider` block. With no opt-outs typed, `threat_intel_mode` is already `"Deny"`.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | From |
|---|---|---|
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` (`name`) |
| `location` | `string` | caller / resource group (`location`) |
| `ip_configuration[*].subnet_id` | `string` | `terraform-azurerm-virtual-network` (`AzureFirewallSubnet` id) |
| `ip_configuration[*].public_ip_address_id` | `string` | `terraform-azurerm-public-ip` (`id`) |
| `management_ip_configuration.subnet_id` | `string` | `terraform-azurerm-virtual-network` (`AzureFirewallManagementSubnet` id) |
| `firewall_policy_id` | `string` | external policy `id`, or an owned `azurerm_firewall_policy` |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Firewall Resource ID (first) | diagnostics, RBAC, downstream |
| `name` | Firewall name | diagnostics / tagging |
| `private_ip_address` | Private IP of the first VNet IP configuration | route tables (UDR next hop) |
| `network_rule_collection_ids` | map: key → ID | downstream |
| `application_rule_collection_ids` | map: key → ID | downstream |
| `nat_rule_collection_ids` | map: key → ID | downstream |
| `firewall_policy_ids` | map: key → ID | policy attachment, RBAC |
| `firewall_policy_rule_collection_group_ids` | map: key → ID | downstream |

## 📚 Example Library

<details><summary><strong>1 · Minimal VNet firewall (hardened defaults)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-min"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]
}
```

> 🔒 With nothing else typed, `sku_tier = "Standard"` and `threat_intel_mode = "Deny"`. The firewall actively blocks known-malicious traffic out of the box.
</details>

<details><summary><strong>2 · Classic network rule collection (L3/L4 allowlist)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-net"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  network_rule_collections = {
    core-egress = {
      name     = "core-egress"
      priority = 200
      action   = "Allow"
      rules = [{
        name              = "ntp"
        source_addresses  = ["10.0.0.0/8"]
        destination_ports = ["123"]
        protocols         = ["UDP"]
        destination_fqdns = ["time.windows.com"]
      }]
    }
  }
}
```

> 💡 Classic rule collections attach directly to the firewall by name; use them only when `firewall_policy_id` is null.
</details>

<details><summary><strong>3 · Classic application rule collection (FQDN egress)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-app"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  application_rule_collections = {
    web = {
      name     = "allow-web"
      priority = 300
      action   = "Allow"
      rules = [{
        name             = "microsoft-updates"
        source_addresses = ["10.0.0.0/8"]
        target_fqdns     = ["*.microsoft.com", "*.windowsupdate.com"]
        protocol = [
          { type = "Https", port = 443 },
          { type = "Http", port = 80 },
        ]
      }]
    }
  }
}
```

> ℹ️ DNS proxy (see example 7) is required for FQDN filtering when clients resolve names through the firewall.
</details>

<details><summary><strong>4 · Classic DNAT rule collection (inbound publish)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-dnat"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  nat_rule_collections = {
    rdp = {
      name     = "inbound-rdp"
      priority = 400
      action   = "Dnat"
      rules = [{
        name                  = "rdp-to-jumpbox"
        source_addresses      = ["203.0.113.0/24"]
        destination_addresses = [var.firewall_public_ip_address] # the firewall's public IP
        destination_ports     = ["3389"]
        protocols             = ["TCP"]
        translated_address    = "10.0.1.4"
        translated_port       = "3389"
      }]
    }
  }
}
```

> ⚠️ Restrict `source_addresses` to known administrative ranges. Publishing RDP/SSH to `0.0.0.0/0` is exactly the risky move the secure defaults are designed to make you type on purpose.
</details>

<details><summary><strong>5 · Premium tier with an owned policy and IDPS (Deny)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-premium"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"
  sku_tier            = "Premium"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  firewall_policies = {
    hub = {
      name = "afwp-premium"
      sku  = "Premium"
      intrusion_detection = {
        mode = "Deny" # actively block signature matches, not just alert
      }
    }
  }

  # attach the owned policy to the firewall
  firewall_policy_id = null # see example 10 to wire the owned policy id through a composition
}
```

> 🔒 `intrusion_detection.mode = "Deny"` turns IDPS from detection into prevention. IDPS requires `sku_tier = "Premium"` on the firewall and `sku = "Premium"` on the policy.
</details>

<details><summary><strong>6 · Forced tunneling with a management subnet</strong></summary>

```hcl
module "firewall" {
  source                      = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                        = "afw-forced-tunnel"
  resource_group_name         = "rg-network-hub"
  location                    = "eastus"
  sku_name                    = "AZFW_VNet"

  ip_configuration            = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  management_ip_configuration = {
    name                 = "management"
    subnet_id            = var.azure_firewall_management_subnet_id # subnet named "AzureFirewallManagementSubnet"
    public_ip_address_id = var.firewall_management_public_ip_id
  }
}
```

> ⚠️ Adding, removing, or repointing `management_ip_configuration.subnet_id` forces a new firewall. Its subnet must be named exactly `AzureFirewallManagementSubnet`.
</details>

<details><summary><strong>7 · DNS proxy with custom resolvers</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-dns"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  dns_servers       = ["10.0.0.4", "10.0.0.5"]
  dns_proxy_enabled = true

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]
}
```

> 💡 Enabling DNS proxy lets the firewall resolve FQDNs consistently, which is what makes FQDN-based network and application rules reliable.
</details>

<details><summary><strong>8 · Zone-redundant deployment</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-zonal"
  resource_group_name = "rg-network-hub"
  location            = "eastus2"
  sku_name            = "AZFW_VNet"

  zones = ["1", "2", "3"]

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]
}
```

> ⚠️ `zones` is force-new and only valid in AZ-enabled regions. The public IP(s) should be zone-redundant to match.
</details>

<details><summary><strong>9 · Attach an external firewall policy by id</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-policy-attached"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"
  sku_tier            = "Premium"

  firewall_policy_id = var.central_firewall_policy_id # policy owned elsewhere

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]
}
```

> ℹ️ When `firewall_policy_id` is set, do not also supply classic rule collections — the firewall takes its rules from the policy.
</details>

<details><summary><strong>10 · Policy plus rule collection group (owned, wired by policy_key)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-policy-groups"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"
  sku_tier            = "Premium"

  firewall_policies = {
    hub = {
      name = "afwp-hub"
      sku  = "Premium"
    }
  }

  firewall_policy_rule_collection_groups = {
    baseline = {
      name       = "baseline"
      priority   = 500
      policy_key = "hub" # resolved to the owned policy's id

      network_rule_collection = [{
        name     = "allow-dns"
        priority = 100
        action   = "Allow"
        rule = [{
          name              = "dns"
          protocols         = ["UDP"]
          source_addresses  = ["10.0.0.0/8"]
          destination_ports = ["53"]
          destination_addresses = ["168.63.129.16"]
        }]
      }]

      application_rule_collection = [{
        name     = "allow-web"
        priority = 200
        action   = "Allow"
        rule = [{
          name             = "updates"
          source_addresses = ["10.0.0.0/8"]
          destination_fqdns = ["*.ubuntu.com"]
          protocols = [{ type = "Https", port = 443 }]
        }]
      }]
    }
  }
}
```

> 💡 `policy_key` references a key in `firewall_policies` and is resolved to that policy's `id`, so the group and its policy are created and ordered together inside one module call.
</details>

<details><summary><strong>11 · Multiple public IPs on one firewall</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-multi-pip"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [
    {
      name                 = "primary"
      subnet_id            = var.azure_firewall_subnet_id # only the first entry carries the subnet
      public_ip_address_id = var.firewall_public_ip_ids[0]
    },
    {
      name                 = "snat-2"
      public_ip_address_id = var.firewall_public_ip_ids[1]
    },
    {
      name                 = "snat-3"
      public_ip_address_id = var.firewall_public_ip_ids[2]
    },
  ]
}
```

> ℹ️ Extra public IPs expand the SNAT port pool. Exactly one IP configuration supplies the `subnet_id`.
</details>

<details><summary><strong>12 · Virtual WAN secured hub (AZFW_Hub)</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-vwan"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_Hub"
  sku_tier            = "Premium"

  firewall_policy_id = var.vwan_firewall_policy_id # required for the hub SKU

  virtual_hub = {
    virtual_hub_id  = var.virtual_hub_id
    public_ip_count = 2
  }
}
```

> ⚠️ The `AZFW_Hub` SKU uses `virtual_hub` instead of `ip_configuration` and requires a `firewall_policy_id`. Do not set both `ip_configuration` and `virtual_hub`.
</details>

<details><summary><strong>13 · for_each at scale (segmented network rule collections)</strong></summary>

```hcl
locals {
  segments = {
    prod-egress = { priority = 210, cidr = "10.10.0.0/16" }
    dev-egress  = { priority = 220, cidr = "10.20.0.0/16" }
    dmz-egress  = { priority = 230, cidr = "10.30.0.0/16" }
  }
}

module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-segmented"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  network_rule_collections = {
    for k, s in local.segments : k => {
      name     = k
      priority = s.priority
      action   = "Allow"
      rules = [{
        name              = "https-out"
        source_addresses  = [s.cidr]
        destination_ports = ["443"]
        protocols         = ["TCP"]
        destination_addresses = ["*"]
      }]
    }
  }
}
```

> 💡 Keyed maps mean adding or removing one segment never re-indexes the others — no accidental rule churn on unrelated collections.
</details>

<details><summary><strong>14 · Premium policy with managed identity, TLS inspection, and threat-intel allowlist</strong></summary>

```hcl
module "firewall" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"

  name                = "afw-tls"
  resource_group_name = "rg-network-hub"
  location            = "eastus"
  sku_name            = "AZFW_VNet"
  sku_tier            = "Premium"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = var.azure_firewall_subnet_id
    public_ip_address_id = var.firewall_public_ip_id
  }]

  firewall_policies = {
    hub = {
      name = "afwp-tls"
      sku  = "Premium"

      identity = {
        type         = "UserAssigned"
        identity_ids = [var.firewall_identity_id]
      }

      tls_certificate = {
        name                = "inspection-ca"
        key_vault_secret_id = var.tls_ca_secret_id # provision out of band; never commit a value
      }

      intrusion_detection = {
        mode = "Deny"
      }

      threat_intelligence_allowlist = {
        fqdns        = ["telemetry.internal.example.com"]
        ip_addresses = ["198.51.100.0/24"]
      }
    }
  }
}
```

> 🔒 The TLS certificate is referenced by a Key Vault secret ID — the module never accepts the certificate material itself. The user-assigned identity reads that secret at runtime.
</details>

<details><summary><strong>15 · 🏗️ End-to-end composition</strong></summary>

Wire a resource group, a virtual network with an `AzureFirewallSubnet`, a public IP, this firewall, and a route table that forces spoke egress through the firewall.

```hcl
module "resource_group" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"
  name     = "rg-network-hub"
  location = "eastus"
}

module "hub_network" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-virtual-network.git?ref=v1.0.0"
  name                = "vnet-hub"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  address_space       = ["10.0.0.0/16"]

  subnets = {
    AzureFirewallSubnet = {
      name             = "AzureFirewallSubnet" # must be this exact name
      address_prefixes = ["10.0.1.0/26"]
    }
  }
}

module "firewall_pip" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-public-ip.git?ref=v1.0.0"
  name                = "pip-afw-hub"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  allocation_method   = "Static"
  sku                 = "Standard"
}

module "firewall" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-firewall.git?ref=v1.0.0"
  name                = "afw-hub-prod"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location
  sku_name            = "AZFW_VNet"
  sku_tier            = "Premium"

  ip_configuration = [{
    name                 = "primary"
    subnet_id            = module.hub_network.subnet_ids["AzureFirewallSubnet"]
    public_ip_address_id = module.firewall_pip.id
  }]

  firewall_policies = {
    hub = {
      name                     = "afwp-hub-prod"
      sku                      = "Premium"
      threat_intelligence_mode = "Deny"
      intrusion_detection      = { mode = "Deny" }
    }
  }
}

module "spoke_route_table" {
  source              = "git::https://github.com/microsoftexpert/terraform-azurerm-route-table.git?ref=v1.0.0"
  name                = "rt-spoke-egress"
  resource_group_name = module.resource_group.name
  location            = module.resource_group.location

  routes = {
    default = {
      name                   = "to-firewall"
      address_prefix         = "0.0.0.0/0"
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = module.firewall.private_ip_address # the firewall's private IP
    }
  }
}
```

> 🔒 Every spoke associated with `rt-spoke-egress` sends its `0.0.0.0/0` traffic to the firewall's private IP, giving the landing zone a single inspected, threat-intel-denying egress point.
</details>

## 📥 Inputs

**Required:** `name`, `resource_group_name`, `location`, `sku_name`.

**Common optional:** `sku_tier` (default `"Standard"`), `threat_intel_mode` (default `"Deny"`), `ip_configuration`, `management_ip_configuration`, `firewall_policy_id`, `dns_servers`, `dns_proxy_enabled`, `zones`, `virtual_hub`.

**Child collections (keyed maps):** `network_rule_collections`, `application_rule_collections`, `nat_rule_collections`, `firewall_policies`, `firewall_policy_rule_collection_groups`.

**Universal tail:** `tags`, `timeouts`.

<details><summary><strong>Full input schemas</strong></summary>

```hcl
variable "name" { type = string }                # force-new
variable "resource_group_name" { type = string } # force-new
variable "location" { type = string }            # force-new
variable "sku_name" { type = string }            # AZFW_VNet | AZFW_Hub (force-new)

variable "sku_tier"          { type = string }   # Standard | Premium | Basic (default "Standard")
variable "threat_intel_mode" { type = string }   # Off | Alert | Deny (default "Deny")
variable "firewall_policy_id" { type = string }  # default null
variable "dns_servers"       { type = list(string) } # default null
variable "dns_proxy_enabled" { type = bool }     # default null
variable "private_ip_ranges" { type = set(string) }  # default null
variable "zones"             { type = set(string) }  # default null (force-new)

variable "ip_configuration" {
  type = list(object({
    name                 = string
    subnet_id            = optional(string)
    public_ip_address_id = optional(string)
  }))
  default = []
}

variable "management_ip_configuration" {
  type = object({
    name                 = string
    subnet_id            = string
    public_ip_address_id = string
  })
  default = null # add/remove/change subnet_id => force-new
}

variable "virtual_hub" {
  type = object({
    virtual_hub_id  = string
    public_ip_count = optional(number)
  })
  default = null
}

variable "network_rule_collections" {
  type = map(object({
    name     = string
    priority = number
    action   = string # Allow | Deny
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
}

variable "application_rule_collections" {
  type = map(object({
    name     = string
    priority = number
    action   = string # Allow | Deny
    rules = list(object({
      name             = string
      description      = optional(string)
      source_addresses = optional(list(string))
      source_ip_groups = optional(list(string))
      fqdn_tags        = optional(list(string))
      target_fqdns     = optional(list(string))
      protocol = optional(list(object({
        type = string # Http | Https | Mssql
        port = number
      })), [])
    }))
  }))
  default = {}
}

variable "nat_rule_collections" {
  type = map(object({
    name     = string
    priority = number
    action   = string # Dnat | Snat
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
}

variable "firewall_policies" {
  type = map(object({
    name                              = string
    location                          = optional(string) # defaults to the firewall's
    resource_group_name               = optional(string) # defaults to the firewall's
    sku                               = optional(string, "Standard") # force-new
    threat_intelligence_mode          = optional(string, "Deny")
    base_policy_id                    = optional(string)
    private_ip_ranges                 = optional(list(string))
    auto_learn_private_ranges_enabled = optional(bool)
    sql_redirect_allowed              = optional(bool)
    tags                              = optional(map(string))
    dns                               = optional(object({ proxy_enabled = optional(bool), servers = optional(list(string)) }))
    identity                          = optional(object({ type = string, identity_ids = optional(list(string)) }))
    intrusion_detection               = optional(object({ mode = optional(string), private_ranges = optional(list(string)), signature_overrides = optional(list(object({ id = optional(string), state = optional(string) })), []), traffic_bypass = optional(list(object({ name = string, protocol = string, description = optional(string), source_addresses = optional(list(string)), source_ip_groups = optional(list(string)), destination_addresses = optional(list(string)), destination_ports = optional(list(string)), destination_ip_groups = optional(list(string)) })), []) }))
    threat_intelligence_allowlist     = optional(object({ fqdns = optional(list(string)), ip_addresses = optional(list(string)) }))
    tls_certificate                   = optional(object({ name = string, key_vault_secret_id = string }))
    explicit_proxy                    = optional(object({ enabled = optional(bool), http_port = optional(number), https_port = optional(number), enable_pac_file = optional(bool), pac_file_port = optional(number), pac_file = optional(string) }))
    insights                          = optional(object({ enabled = bool, default_log_analytics_workspace_id = string, retention_in_days = optional(number), log_analytics_workspace = optional(list(object({ id = string, firewall_location = string })), []) }))
  }))
  default = {}
}

variable "firewall_policy_rule_collection_groups" {
  type = map(object({
    name               = string
    priority           = number
    policy_key         = optional(string) # references a key in firewall_policies
    firewall_policy_id = optional(string) # or an external policy id (force-new)
    network_rule_collection     = optional(list(object({ ... })), [])
    application_rule_collection = optional(list(object({ ... })), [])
    nat_rule_collection         = optional(list(object({ ... })), [])
  }))
  default = {}
}

variable "tags"     { type = map(string) }       # default {}
variable "timeouts" { type = object({ create = optional(string), read = optional(string), update = optional(string), delete = optional(string) }) } # default null
```

> ℹ️ In `firewall_policy_rule_collection_groups`, the nested `network_rule_collection` / `application_rule_collection` / `nat_rule_collection` shapes mirror their classic counterparts; `nat_rule_collection` uses a numeric `translated_port` and a singular `destination_address`.
</details>

## 🧾 Outputs

| Output | Description | Notes |
|---|---|---|
| `id` | Firewall Resource ID | emitted first |
| `name` | Firewall name | |
| `location` | Azure region, in the canonical form Azure uses. | Read from the resource, not `var.location`. |
| `private_ip_address` | Private IP of the first VNet IP configuration | null for `AZFW_Hub` |
| `ip_configuration_private_ip_addresses` | List of private IPs across VNet IP configurations | |
| `virtual_hub_private_ip_address` | Private IP for an `AZFW_Hub` firewall | null for `AZFW_VNet` |
| `virtual_hub_public_ip_addresses` | Public IPs for an `AZFW_Hub` firewall | empty for `AZFW_VNet` |
| `network_rule_collection_ids` | map: key → ID | |
| `application_rule_collection_ids` | map: key → ID | |
| `nat_rule_collection_ids` | map: key → ID | |
| `firewall_policy_ids` | map: key → ID | |
| `firewall_policy_rule_collection_group_ids` | map: key → ID | |

## 🧠 Architecture Notes

- **One keystone, keyed children.** `azurerm_firewall.this` is the single keystone; every rule record and policy is a `for_each` map keyed by a stable identifier. A key rename or removal touches only that one child.
- **Two rule models, mutually exclusive on the wire.** Classic rule collections attach to the firewall by `azure_firewall_name`; the policy model attaches via `firewall_policy_id`. A firewall consumes rules from exactly one model at a time — set `firewall_policy_id` **or** supply classic collections, never both.
- **Force-new fields bite.** `name`, `resource_group_name`, `location`, `sku_name`, and `zones` all force a new firewall, as does toggling `management_ip_configuration`. `sku_tier` is the notable exception — it upgrades in place, so moving Standard → Premium to enable IDPS does not recreate the firewall.
- **Subnet naming is a platform contract.** The `AZFW_VNet` SKU requires a subnet named exactly `AzureFirewallSubnet`; forced tunneling requires one named exactly `AzureFirewallManagementSubnet`. The module passes the subnet IDs you supply — name them correctly upstream.
- **`policy_key` resolves owned policies.** A rule collection group set with `policy_key` is wired to the owned policy's `id` via `try(azurerm_firewall_policy.this[key].id, firewall_policy_id)`, so ordering (policy before group) is expressed implicitly with no `depends_on`.
- **Secrets stay out.** TLS inspection references a Key Vault secret ID; the module never accepts certificate material and emits no secret outputs.
- **`features {}` is the caller's.** The module declares no `provider` block; the root module owns `provider "azurerm" { features {} }`, auth, and subscription selection.

## 🧱 Design Principles

| Concern | Secure default (empty call) | Opt-out (caller types it) |
|---|---|---|
| Threat-intelligence filtering | `threat_intel_mode = "Deny"` (block + log) | set `"Alert"` or `"Off"` |
| Policy threat intelligence | `firewall_policies[*].threat_intelligence_mode = "Deny"` | set `"Alert"` or `"Off"` |
| Deployment model | `sku_name` explicit; no accidental public hub | choose `AZFW_Hub` deliberately |
| IDPS (Premium) | `intrusion_detection.mode = "Deny"` in the hardened example | set `"Alert"` or omit |
| Forced tunneling | off unless `management_ip_configuration` is supplied | supply the management block |
| Inbound exposure | no DNAT rules unless declared | add a `nat_rule_collections` entry with a scoped `source_addresses` |
| Secret material | referenced by Key Vault secret ID only | — (never accepted inline) |

## 🚀 Runbook

```powershell
# from the module folder — offline, no cloud calls
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the module with `?ref=v1.0.0` — never a moving branch.
- The caller applies from CI against real credentials; this module is plan-only during authoring and review.

## 🧪 Testing

The offline proof gate:

- `terraform init -backend=false` resolves the pinned `azurerm ~> 4.0` provider without a backend.
- `terraform validate` proves the configuration is internally consistent and type-correct against the pinned provider schema — every `object()` schema, enum `validation {}`, and dynamic block is checked here.
- `terraform fmt -check` enforces canonical formatting.

`validate` and `fmt` never call Azure. Only `terraform plan` (run by a human from CI) exercises the ARM API and confirms subnet naming, SKU/tier compatibility, and rule semantics.

## 💬 Example Output

```text
Apply complete! Resources: 4 added, 0 changed, 0 destroyed.

Outputs:

id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-hub/providers/Microsoft.Network/azureFirewalls/afw-hub-prod"
name                = "afw-hub-prod"
private_ip_address  = "10.0.1.4"
firewall_policy_ids = {
  "hub" = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-hub/providers/Microsoft.Network/firewallPolicies/afwp-hub-prod"
}
network_rule_collection_ids = {}
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `SubnetNotFound` / firewall fails to place | The VNet has no subnet named exactly `AzureFirewallSubnet` | Create that subnet (exact name) and pass its `id` in `ip_configuration` |
| Plan wants to replace the firewall on a rename | `name` / `resource_group_name` / `location` / `sku_name` / `zones` are force-new | Keep these stable; treat a change as an intentional recreate |
| Rules appear but are not enforced | Both `firewall_policy_id` and classic collections are set | Use one model only — a policy **or** classic collections |
| `intrusion_detection` rejected | `sku_tier` (or policy `sku`) is not `Premium` | Set both the firewall `sku_tier` and policy `sku` to `Premium` |
| Forced-tunnel change recreates the firewall | Adding/removing/repointing `management_ip_configuration` is force-new | Plan the management subnet up front; schedule the recreate |
| `provider not initialized` in isolation | No caller-side `features {}` block | Configure `provider "azurerm" { features {} }` in the root module |
| Rule collection group not attached | `policy_key` does not match a `firewall_policies` key and `firewall_policy_id` is null | Supply a valid `policy_key` or an external `firewall_policy_id` |

## 🔗 Related Docs

- [`azurerm_firewall`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall)
- [`azurerm_firewall_policy`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall_policy)
- [`azurerm_firewall_policy_rule_collection_group`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall_policy_rule_collection_group)
- [`azurerm_firewall_network_rule_collection`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall_network_rule_collection)
- [`azurerm_firewall_application_rule_collection`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall_application_rule_collection)
- [`azurerm_firewall_nat_rule_collection`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/firewall_nat_rule_collection)
- Sibling modules: `terraform-azurerm-resource-group`, `terraform-azurerm-virtual-network`, `terraform-azurerm-public-ip`, `terraform-azurerm-route-table`, `terraform-azurerm-monitor-diagnostic-setting`, `terraform-azurerm-role-assignments`.
- This module's `SCOPE.md` — the cross-module contract.

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
