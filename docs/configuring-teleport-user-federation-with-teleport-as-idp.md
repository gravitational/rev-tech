# Configuring Teleport User Federation with Teleport as the Identity Provider

> [!CAUTION]
> Please note that this repository was developed for testing environments and should not be used as is in your production environment. It is intended to serve as a reference or example. Use at your own risk; no support or warranty provided.

This guide covers how to configure a Teleport Tenant (**Parent**) to act as the IdP source to another Teleport Tenant (**Child**).

Goal is to provide an alternative approach to Trusted Cluster setup with less overhead.
At the end of this guide we'll have the following components configured:
- A SAML Auth Connectors in the **Child** tenant.
- Map **Parent** tenant's user permission to the federated user of the **Child** tenant.
- A SAML Application in the **Parent** tenant to allow user authentication.

> [!WARNING]
> This is NOT a 1:1 replacement of Trusted Cluster and meant to facilitate user provisioning based on another Teleport tenant.
> Key difference is that a user must have direct access to both tenants.

## Prerequisites
- Administrative access to both Teleport tenants (**Parent** & **Child**)

## Auth Connector Setup
1. Start by login into the **Child** tenant as an administrator
2. Navigate to `Zero Trust Access` and select `Auth Connectors`
3. Once in the Auth Connectors page, click the `Add Auth Connector` in the top right corner.
4. Select `SAML Connector` option from the Select an Auth Connector to set up
5. Give the new connector a name under `metadata.name`
6. Update the `spec.display` to be user-friendly name to show on the login page
7. Update the `spec.acs` to substitute the following:
   > This will be referenced in `SP Entity ID / Audience URI` field of SAML Application configuration
   1. Replace `<cluster-url>` with **Child** tenant domain name.
   2. Replace `new_saml_connector` at the end of the line to match `metadata.name`
8. Update the `spec.attributes_to_roles` to map desired **Parent** roles to **Child** roles
    > Ensure to use `urn:oid:1.3.6.1.4.1.5923.1.1.1.1` as the `name` field value.
9. Delete the prefilled `spec.entity_descriptor`. This will be populated using next step.
10. Add `spec.entity_descriptor_url` to point to the **Parent** tenant `https://<cluster-url>/enterprise/saml-idp/metadata`.
    > Replace `<cluster-url>` with **Parent** tenant domain name. <br/>This will dynamically populate the `spec.entity_descriptor` during the creation process
11. Add `spec.allow_idp_initiated` and set to `true` to allow **Parent** tenant to initiate the login process.
   > [!WARNING] 
   > **This feature is potentially unsafe and should be used with caution.**<br/>Enabling IdP-initiated login comes with notable security risks such as:
   > - Possibility of replay attacks on the SAML payload giving an attacker a secret web session
   > - Increased risk of session hijacking and impersonation attacks based on intercepting SAML communications
12. Finally click Save Changes

## Enroll new SAML Application
1. Login into the **Parent** tenant as an administrator
2. Click Enroll New Resource in the top right corner.
   > Alternatively click `Add New` in the bottom of left navigation panel
3. Search for `SAML Application` in the Enroll a New Resource page
4. Select the `SAML Application (Generic)` option from the results
5. Scroll down and click `Next`
6. Set the `App Name` to a desired name that indicate which Child Teleport tenant this would be.
7. Set the `SP Entity ID / Audience URI` to match the `spec.acs` of the Auth Connector
8. Repeat the same value for `ACS URL / SP SSO URL` field as well
9. Add any desired labels in the `Add Labels` section for RBAC control.
10. Populate the `Attribute mapping` to pass user traits to the **Child** tenant.
    1. Set the `Attribute Name` to the desired trait key for **Child** tenant.
    2. Set the `Attribute Name Format` to `unspecified`
    3. Set the `Attribute Value` to corresponding **Parent** tenant trait key using the following format `user.spec.traits.<trait-key>`.
    > Attribute Name: `logins`<br/>Attribute Name Format: `unspecified`<br/>Attribute Value: `user.spec.traits.logins`
11. Once all attributes are mapped, click Finish to create the SAML Application.

## IaC Examples

### Terraform

```terraform
variable "parent_tenant" {
  description = "Parent Teleport tenant domain"
  type = string

  validation {
    condition = (
    length(var.parent_tenant) <= 253 &&
    can(regex(
      "^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\\.)+[a-zA-Z]{2,63}$",
      var.parent_tenant
    ))
    )
    error_message = "The value must be a domain name, for example parent.example.com. Do not use http://, https://, a port (:8080), or a path (/page)."
  }
}
variable "child_tenant" {
  description = "Child Teleport tenant domain"
  type = string

  validation {
    condition = (
    length(var.child_tenant) <= 253 &&
    can(regex(
      "^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\\.)+[a-zA-Z]{2,63}$",
      var.child_tenant
    ))
    )
    error_message = "The value must be a domain name, for example child.example.com. Do not use http://, https://, a port (:8080), or a path (/page)."
  }
}
variable "saml_app_name" {
  description = "Name of the SAML app shows in the Teleport Console, for example Child"
}
variable "saml_connector" {
  description = "SAML connector configuration"
  type = object({
    name         = string
    display_name = string
  })

  default = {
    name         = "root"
    display_name = "SSO"
  }
}
variable "allow_idp_initiated" {
  description = "Enable the Root tenant to initiate a login process without having to click the SSO button on the Child tenant"
  default     = true
}
variable "tsh_dir" {
  description = "Path to the .tsh directory containing the Teleport credentials"
  default     = "~/.tsh"
}

terraform {
  required_version = ">= 1.0.0"

  required_providers {
    teleport = {
      source  = "terraform.releases.teleport.dev/gravitational/teleport"
      version = "~> 18.0"
    }
  }
}

provider "teleport" {
  addr         = "${var.parent_tenant}:443"
  profile_name = var.parent_tenant
  profile_dir  = pathexpand(var.tsh_dir)
}

provider "teleport" {
  alias        = "child"
  addr         = "${var.child_tenant}:443"
  profile_name = var.child_tenant
  profile_dir  = pathexpand(var.tsh_dir)
}

resource "teleport_saml_connector" "connector" {
  provider = teleport.child
  version = "v2"

  metadata = {
    name = var.saml_connector.name
  }

  spec = {
    display             = var.saml_connector.display_name
    allow_idp_initiated = var.allow_idp_initiated
    attributes_to_roles = [
      {
        "name"  = "urn:oid:1.3.6.1.4.1.5923.1.1.1.1",
        "value" = "editor",
        "roles" = [
          "editor"
        ]
      },
      {
        "name"  = "urn:oid:1.3.6.1.4.1.5923.1.1.1.1",
        "value" = "auditor",
        "roles" = [
          "auditor"
        ]
      },
      {
        "name"  = "urn:oid:1.3.6.1.4.1.5923.1.1.1.1",
        "value" = "access",
        "roles" = [
          "access",
        ]
      },
      {
        "name"  = "urn:oid:1.3.6.1.4.1.5923.1.1.1.1",
        "value" = "*",
        "roles" = [
          "requester"
        ]
      },
    ]

    acs                   = "https://${var.child_tenant}/v1/webapi/saml/acs/${var.saml_connector.name}"
    entity_descriptor_url = "https://${var.parent_tenant}/enterprise/saml-idp/metadata"
  }
}


resource "teleport_saml_idp_service_provider" "saml_idp_service_provider" {
  provider = teleport

  version = "v1"
  metadata = {
    name = var.saml_app_name
    labels = {
      tenant = teleport_saml_connector.connector.metadata.name
    }
  }

  spec = {
    acs_url   = teleport_saml_connector.connector.spec.acs
    entity_id = teleport_saml_connector.connector.spec.acs
    attribute_mapping = [
      {
        name        = "logins"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.logins"
      },
      {
        name        = "windows_logins"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.windows_logins"
      },
      {
        name        = "kubernetes_groups"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.kubernetes_groups"
      },
      {
        name        = "kubernetes_users"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.kubernetes_users"
      },
      {
        name        = "db_users"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.db_users"
      },
      {
        name        = "db_roles"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.db_roles"
      },
      {
        name        = "db_names"
        name_format = "urn:oasis:names:tc:SAML:2.0:attrname-format:unspecified"
        value       = "user.spec.traits.db_names"
      },
    ]
  }
}
```
