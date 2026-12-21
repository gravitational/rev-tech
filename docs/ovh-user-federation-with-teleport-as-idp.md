# OVH User Federation with Teleport as the Identit   y Provider

> [!CAUTION]
> Please note that this repository was developed for testing environments and should not be used as is in your production environment. It is intended to serve as a reference or example. Use at your own risk; no support or warranty provided.

This guide covers how to configure a Teleport Tenant to act as the IdP source for OVHCloud.

Goal is to allow Teleport users to authenticate with OVH account with correct user permissions.

At the end of this guide we'll have the following components configured:
- A SAML Auth Connectors in the OVHCloud account.
- Map Teleport tenant's user permission to the federated user of the OVHCloud account.
- A SAML Application in the Teleport tenant to allow user authentication.

## Prerequisites
- Administrative access to Teleport tenant.
- Administrative access to OVHCloud account.
- Download the XML metadata from Teleport tenant
  > `curl -L 'https://<cluster-url>/enterprise/saml-idp/metadata' -o metadata.xml`
- Retrieve the OVHCloud account [Customer ID](https://docs.ovhcloud.com/en/guides/account-and-service-management/account-information/faq-account-management)
  > Your username or customer ID — also called a NIC handle — is located in the top right-hand corner of your last invoice. It looks like this: “aa00000-ovh” (the first letters are normally the initials of the person who created the account). This username is also included in all emails sent by OVHcloud (account creation confirmation email, order confirmations, renewal emails, etc.).
- Teleport CLI clients installed
- `yq` CLI tooling installed

## Auth Connector Setup
1. Start by login as an **Administrator** into the [OVHCloud Console](https://www.ovh.com/auth)
2. Expand **Identity and Access Management** section on the navigation panel and click **Identities**
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-step-2.png" alt=""/>
   > </details>
3. Switch to **SSO** tab and select **Connect via SSO** option
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-step-3.png" alt=""/>
   > </details>
4. Populate the SSO configuration fields as shows below and click **Add**
   > - Set **User attribute name** to `subject`
   > - Set **Group attribute name** to `groups`
   > - Set **XML metadata** to the content of the downloaded metadata file
   > - Enable **Sign SAMLv2 requests**
   > > <details>
   > > <summary>Click to expand</summary>
   > > <img src="assets/ovh-step-4.png" alt=""/>
   > > </details>
5. Note down the **Connection information** required to configure Teleport SAML App
   > - Entity ID
   > - Metadata URL
   > - Assertion Consumer Service URL
   > > <details>
   > > <summary>Click to expand</summary>
   > > <img src="assets/ovh-step-5.png" alt=""/>
   > > </details>

## Enroll new SAML Application
1. Login into the Teleport tenant as an administrator
2. Click Enroll New Resource in the top right corner.
   > Alternatively click `Add New` in the bottom of left navigation panel
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-2.png" alt=""/>
   > </details>
3. Search for `SAML Application` in the Enroll a New Resource page
4. Select the `SAML Application (Generic)` option from the results
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-4.png" alt=""/>
   > </details>
5. Scroll down and click `Next`
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-5.png" alt=""/>
   > </details>
6. Set the `App Name` to a desired name that indicate which OVHCloud account this would be.
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-6.png" alt=""/>
   > </details>
7. Set the `SP Entity ID / Audience URI` to the `Entity ID` from the **Connection information** page
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-7.png" alt=""/>
   > </details>
8. Set the `ACS URL / SP SSO URL` to the `Assertion Consumer Service URL` from the **Connection information** page
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-8.png" alt=""/>
   > </details>
9. Add any desired labels in the `Add Labels` section for RBAC control.
   > <details>
   > <summary>Click to expand</summary>
   > <img src="assets/ovh-teleport-step-9.png" alt=""/>
   > </details>
10. Populate the `Attribute mapping` to pass user traits to the OVHCloud.
    1. Set the `Attribute Name` to the desired trait key for OVHCloud.
    2. Set the `Attribute Name Format` to `unspecified`
    3. Set the `Attribute Value` to corresponding Teleport tenant trait key using the following format `user.spec.traits.<trait-key>`.
    > Attribute Name: `groups`<br/>Attribute Name Format: `unspecified`<br/>Attribute Value: `user.spec.traits.groups`
    > <details>
    > <summary>Click to expand</summary>
    > <img src="assets/ovh-teleport-step-10.png" alt=""/>
    > </details>
11. Once all attributes are mapped, click Finish to create the SAML Application.
    > <details>
    > <summary>Click to expand</summary>
    > <img src="assets/ovh-teleport-step-11.png" alt=""/>
    > </details>

### Enable one-click sign-in to OVH     
By default, Teleport sends the user's browser to the designated URL of ACS response.
OVH SSO requires users to enter the account NIC handle as the **Account ID or email address** to trigger SSO process.
![ovh-landing-pad.png](assets/ovh-landing-zone.png)
To copy this behavior, set launch_urls so Teleport opens the sign-in page with the NIC handle already filled in. 
1. Start by downloading the SAML Application configuration from the Teleport tenant
   > `tctl get saml_idp_service_provider/<app-name> > ovh.yaml` *(step 6 above)*
2. Add the `launch_urls` to include the below URL pattern
   > `https://www.ovh.com/auth/?action=connect&account=<NIC handle>/idp`
   > Query parameters:
   > - **account**: SSO trigger which consist of Customer ID (NIC handle) to trigger the SSO process `/idp`
   > - **action**: Automatically trigger login button on page load
   > ```shell
   > yq -i '.spec.launch_urls = ["https://www.ovh.com/auth/?action=connect&account=<NIC handle>/idp"]' ovh.yaml
   > ```
3. Apply the new changes to the existing application
   > `tctl create -f ovh.yaml`
