# Altissimo - Google Billing Account (Terraform Module)

[![Validate](https://github.com/altissimo-hq/terraform-google-billing-account/actions/workflows/validate.yaml/badge.svg)](https://github.com/altissimo-hq/terraform-google-billing-account/actions/workflows/validate.yaml)
[![Terraform Registry](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fregistry.terraform.io%2Fv1%2Fmodules%2Faltissimo-hq%2Fbilling-account%2Fgoogle&query=%24.version&label=Terraform%20Registry&prefix=v&logo=terraform&logoColor=white&color=7B42BC)](https://registry.terraform.io/modules/altissimo-hq/billing-account/google/latest)
[![Downloads](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fregistry.terraform.io%2Fv1%2Fmodules%2Faltissimo-hq%2Fbilling-account%2Fgoogle&query=%24.downloads&label=downloads&color=blue)](https://registry.terraform.io/modules/altissimo-hq/billing-account/google/latest)
[![Terraform >=1.3](https://img.shields.io/badge/Terraform-%3E%3D1.3-844FBA?logo=terraform&logoColor=white)](https://github.com/altissimo-hq/terraform-google-billing-account/blob/main/main.tf)
[![Google Provider >=6.0](https://img.shields.io/badge/google-%3E%3D6.0-4285F4?logo=googlecloud&logoColor=white)](https://registry.terraform.io/providers/hashicorp/google/latest)
[![External Provider >=2.2.0](https://img.shields.io/badge/external-%3E%3D2.2.0-5C4EE5?logo=hashicorp&logoColor=white)](https://registry.terraform.io/providers/hashicorp/external/latest)
[![Agent Skill](https://img.shields.io/badge/Agent_Skill-altissimo--hq%2Fagent--skills-0A7EA4)](https://github.com/altissimo-hq/agent-skills)
[![License](https://img.shields.io/github/license/altissimo-hq/terraform-google-billing-account)](https://github.com/altissimo-hq/terraform-google-billing-account/blob/main/LICENSE)

A Terraform module that manages an **existing** Google Cloud billing account: its IAM policy and its budgets. It doesn't create billing accounts.

Published on the Terraform Registry as [`altissimo-hq/billing-account/google`](https://registry.terraform.io/modules/altissimo-hq/billing-account/google).

## Usage

```hcl
# Needed when Terraform runs with user credentials (gcloud auth
# application-default login): the Cloud Billing and Budgets APIs need a quota
# project with both APIs enabled. Use an aliased provider so the rest of the
# config doesn't bill its API calls to this project.
provider "google" {
  alias                 = "billing"
  billing_project       = "my-billing-project"
  user_project_override = true
}

module "billing_account" {
  source  = "altissimo-hq/billing-account/google"
  version = "~> 3.0"
  providers = {
    google = google.billing
  }

  billing_account_name = "My Billing Account" # or billing_account_id, not both

  budgets = {
    "Monthly Budget" = {
      amount                           = 500
      alert_pubsub_topic               = "projects/my-billing-project/topics/budget-notifications"
      disable_default_iam_recipients   = false
      threshold_rules = [
        { threshold_percent = 0.5, spend_basis = "CURRENT_SPEND" },
        { threshold_percent = 0.9, spend_basis = "CURRENT_SPEND" },
        { threshold_percent = 1.0, spend_basis = "CURRENT_SPEND" },
        { threshold_percent = 1.0, spend_basis = "FORECASTED_SPEND" },
      ]
    }
  }

  # Option 1 — authoritative: replaces every role on the billing account.
  iam_policy = {
    "roles/billing.admin" = ["user:admin@example.com"]
  }

  # Option 2 — additive (mutually exclusive with iam_policy): ensures listed
  # bindings exist without removing other members managed elsewhere.
  # iam_members = {
  #   "roles/billing.admin" = ["group:cloud-billing@example.com"]
  # }
}
```

## Things to know

* **One of `billing_account_id` or `billing_account_name`.** Give exactly one. The display name is free text, so the ID is the safer key.
* **Provider settings come from the caller.** The module has no `provider` block of its own (since 2.0.0), so it uses your `google` provider's credentials and settings, and works with `count`, `for_each` and `depends_on`. With user credentials, pass a provider with `billing_project` and `user_project_override = true`, as above. Prefer an aliased provider: setting them on your default provider sends every API call in the config through that project, which then needs every API the config uses. Without them, a service account's own project is used as the quota project.
* **`iam_policy` vs `iam_members`.** They are mutually exclusive.
  * `iam_policy` is **authoritative**: when set, it replaces every role on the billing account, so list every billing admin and user to keep, and read the plan. Leave it `null` (default) to leave the authoritative policy unmanaged.
  * `iam_members` is **additive**: creates one `google_billing_account_iam_member` per role/member pair without touching other members on the account. Use this when another party also manages IAM on the billing account.
* **Budgets** are keyed by display name and created directly with `google_billing_budget`.
  * `amount` is in the billing account's currency.
  * `projects` takes project IDs (resolved to project numbers automatically); leave it out to cover every project on the account.
  * `services` takes service IDs without the `services/` prefix (for example `6F81-5844-456A`, Compute Engine; see [the SKU list](https://cloud.google.com/skus/)); leave it out for all services.
  * Use `threshold_rules` to mix `CURRENT_SPEND` and `FORECASTED_SPEND` rules in a single budget, or use `alert_spent_percents` + `alert_spend_basis` for a uniform list (defaults to 50%, 70% and 100% of `CURRENT_SPEND`, counting all credits).
  * Alerts go to `alert_pubsub_topic` and `monitoring_notification_channels`. By default, Google also emails the account's billing admins and users; set `disable_default_iam_recipients = true` (with at least one Pub/Sub topic or notification channel) to suppress those emails.
  * The `budgets` output has each managed budget's resource name.
* **`gcloud_command`** (optional) runs `gcloud billing budgets list` to output the names of every budget on the account, including ones Terraform doesn't manage. It needs `billing_project_id` as the quota project.

## Upgrading from 2.x

* **Native `google_billing_budget`:** 3.0.0 replaces the `terraform-google-modules/project-factory//modules/budget` submodule with native `google_billing_budget` resources, removing the `google < 9` provider ceiling and adding `threshold_rules` and `disable_default_iam_recipients`. Existing callers do not need to change their `budgets` input, but the resource address changes. To upgrade in place without recreating existing budgets, move each budget in state before applying:

  ```sh
  terraform state mv \
    'module.<name>.module.budget["<budget display name>"].google_billing_budget.budget[0]' \
    'module.<name>.google_billing_budget.budget["<budget display name>"]'
  ```

## Upgrading from 1.x

* **The provider:** 1.x had its own provider block; 2.x uses yours. When you run with user credentials, pass a provider with `billing_project` and `user_project_override = true` (see Usage).
* **`iam_policy` that you set:** no change. Terraform moves `google_billing_account_iam_policy.billing_account` to `[0]` on its own.
* **`iam_policy` that you left out:** in 1.x it defaulted to `{}`, an authoritative empty policy. In 2.x it defaults to `null`, so the plan shows `google_billing_account_iam_policy.billing_account` being destroyed. Read the plan before applying: destroying an IAM policy resource can set an empty policy. To stop managing the policy and keep whatever the account has now, remove it from state first:

  ```sh
  terraform state rm 'module.<name>.google_billing_account_iam_policy.billing_account'
  ```

---

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.3 |
| <a name="requirement_external"></a> [external](#requirement\_external) | >= 2.2.0 |
| <a name="requirement_google"></a> [google](#requirement\_google) | >= 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_external"></a> [external](#provider\_external) | >= 2.2.0 |
| <a name="provider_google"></a> [google](#provider\_google) | >= 6.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_billing_account_iam_member.billing_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/billing_account_iam_member) | resource |
| [google_billing_account_iam_policy.billing_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/billing_account_iam_policy) | resource |
| [google_billing_budget.budget](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/billing_budget) | resource |
| [external_external.gcloud_billing_budgets_list](https://registry.terraform.io/providers/hashicorp/external/latest/docs/data-sources/external) | data source |
| [google_billing_account.account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/billing_account) | data source |
| [google_iam_policy.billing_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/iam_policy) | data source |
| [google_project.budget_projects](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/project) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_billing_account_id"></a> [billing\_account\_id](#input\_billing\_account\_id) | Google Billing Account ID (one of billing\_account\_id or billing\_account\_name must be specified) | `string` | `null` | no |
| <a name="input_billing_account_name"></a> [billing\_account\_name](#input\_billing\_account\_name) | Google Billing Account Display Name (one of billing\_account\_id or billing\_account\_name must be specified) | `string` | `null` | no |
| <a name="input_billing_project_id"></a> [billing\_project\_id](#input\_billing\_project\_id) | Project used as the quota project for the gcloud budget list (gcloud\_command).<br/>Required only when gcloud\_command is set. The Terraform resources use the<br/>caller's google provider; see the README for the billing\_project and<br/>user\_project\_override settings it needs. | `string` | `null` | no |
| <a name="input_budgets"></a> [budgets](#input\_budgets) | Budgets to create, keyed by display name. amount is in the billing account's<br/>currency. projects takes project IDs (empty: the whole account), services takes<br/>service IDs without the services/ prefix (e.g. 6F81-5844-456A for Compute Engine;<br/>empty: all services). Use threshold\_rules to mix CURRENT\_SPEND and FORECASTED\_SPEND<br/>rules in one budget, or alert\_spent\_percents + alert\_spend\_basis for a uniform list<br/>(defaults to 50%, 70% and 100% of CURRENT\_SPEND). Set disable\_default\_iam\_recipients<br/>= true to send alerts only to alert\_pubsub\_topic / monitoring\_notification\_channels<br/>without emailing billing admins and users. | <pre>map(object({<br/>    alert_pubsub_topic               = optional(string)<br/>    alert_spend_basis                = optional(string)<br/>    alert_spent_percents             = optional(list(number))<br/>    amount                           = number<br/>    calendar_period                  = optional(string)<br/>    credit_types_treatment           = optional(string)<br/>    custom_period_end_date           = optional(string)<br/>    custom_period_start_date         = optional(string)<br/>    disable_default_iam_recipients   = optional(bool)<br/>    labels                           = optional(map(string))<br/>    monitoring_notification_channels = optional(list(string))<br/>    projects                         = optional(list(string))<br/>    services                         = optional(list(string))<br/>    threshold_rules = optional(list(object({<br/>      threshold_percent = number<br/>      spend_basis       = optional(string, "CURRENT_SPEND")<br/>    })))<br/>  }))</pre> | `{}` | no |
| <a name="input_gcloud_command"></a> [gcloud\_command](#input\_gcloud\_command) | Path to the gcloud cli. Set to the path to the gcloud cli (this will be "gcloud"<br/>for most users, or "/path/to/gcloud" if you have installed it in a non-standard<br/>location). Defaults to null, which disables the gcloud query as well as the<br/>ability to output a list of unmanaged budgets. | `string` | `null` | no |
| <a name="input_iam_members"></a> [iam\_members](#input\_iam\_members) | Additive IAM bindings for the billing account: a map of role to members.<br/>Ensures each listed role/member binding is present without removing other<br/>members on the account. Use this when another party also manages IAM on the<br/>billing account. Mutually exclusive with iam\_policy. | `map(list(string))` | `{}` | no |
| <a name="input_iam_policy"></a> [iam\_policy](#input\_iam\_policy) | Authoritative IAM policy for the billing account: a map of role to members.<br/>It replaces every role on the account, so list every admin and user to keep.<br/>null (the default) leaves the account's authoritative IAM policy unmanaged.<br/>Mutually exclusive with iam\_members. | `map(list(string))` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_billing_account_id"></a> [billing\_account\_id](#output\_billing\_account\_id) | Google Billing Account ID (string) |
| <a name="output_billing_account_name"></a> [billing\_account\_name](#output\_billing\_account\_name) | Google Billing Account Display Name (string) |
| <a name="output_billing_account_status"></a> [billing\_account\_status](#output\_billing\_account\_status) | Google Billing Account Status (string) |
| <a name="output_budget_names"></a> [budget\_names](#output\_budget\_names) | List of Billing Account Budget Names (list) |
| <a name="output_budgets"></a> [budgets](#output\_budgets) | Resource names of the budgets this module manages, keyed by display name (billingAccounts/{id}/budgets/{id}) |
| <a name="output_unmanaged_budgets"></a> [unmanaged\_budgets](#output\_unmanaged\_budgets) | Billing account budgets that exist but are not managed by Terraform (list of strings, null if gcloud\_command is null) |
<!-- END_TF_DOCS -->

## Using this module with an AI agent

Altissimo publishes an [agent skill](https://github.com/altissimo-hq/agent-skills) for its
Terraform modules. It teaches AI coding agents how this module behaves, what to check
before an apply, how to upgrade it, and how to report a problem.

- **Claude Code:** `/plugin marketplace add altissimo-hq/agent-skills`, then
  `/plugin install terraform-modules@altissimo-skills`
- **Codex:** `codex plugin marketplace add https://github.com/altissimo-hq/agent-skills.git`,
  then `codex plugin add terraform-modules@altissimo-skills`
- **Other agents:** see the [agent-skills README](https://github.com/altissimo-hq/agent-skills#readme).
