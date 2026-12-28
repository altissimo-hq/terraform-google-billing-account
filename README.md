# Altissimo - Google Billing Account (Terraform Module)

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
  version = "~> 2.0"
  providers = {
    google = google.billing
  }

  billing_account_name = "My Billing Account" # or billing_account_id, not both

  budgets = {
    "Monthly Budget" = {
      amount               = 500
      alert_spent_percents = [0.5, 0.9, 1.0]
    }
  }

  # Optional and authoritative: replaces every role on the billing account.
  iam_policy = {
    "roles/billing.admin" = ["user:admin@example.com"]
  }
}
```

## Things to know

* **One of `billing_account_id` or `billing_account_name`.** Give exactly one. The display name is free text, so the ID is the safer key.
* **Provider settings come from the caller.** The module has no `provider` block of its own (since 2.0.0), so it uses your `google` provider's credentials and settings, and works with `count`, `for_each` and `depends_on`. With user credentials, pass a provider with `billing_project` and `user_project_override = true`, as above. Prefer an aliased provider: setting them on your default provider sends every API call in the config through that project, which then needs every API the config uses. Without them, a service account's own project is used as the quota project.
* **`iam_policy` is authoritative.** When set, it replaces every role on the billing account, so list every billing admin and user to keep, and read the plan. Leave it `null` (the default since 2.0.0) to leave the account's IAM alone.
* **Budgets** are keyed by display name and built with the [`project-factory` budget submodule](https://registry.terraform.io/modules/terraform-google-modules/project-factory/google/latest/submodules/budget), pinned to an exact version. Unless you set them, alerts fire at 50%, 70% and 100% of current spend (`alert_spend_basis = "CURRENT_SPEND"`), counting all credits (`credit_types_treatment = "INCLUDE_ALL_CREDITS"`).
  * `amount` is in the billing account's currency.
  * `projects` takes project IDs; leave it out to cover every project on the account.
  * `services` takes service IDs without the `services/` prefix (for example `6F81-5844-456A`, Compute Engine; see [the SKU list](https://cloud.google.com/skus/)); leave it out for all services.
  * Alerts go to `alert_pubsub_topic` and `monitoring_notification_channels`. With neither set, Google emails the account's billing admins and users.
  * The `budgets` output has each managed budget's resource name.
* **Google provider 9:** the pinned budget submodule allows `google < 9`, so configs using this module stay on provider 8 until the pin is raised.
* **`gcloud_command`** (optional) runs `gcloud billing budgets list` to output the names of every budget on the account, including ones Terraform doesn't manage. It needs `billing_project_id` as the quota project.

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

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_budget"></a> [budget](#module\_budget) | terraform-google-modules/project-factory/google//modules/budget | 18.4.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [google_billing_account_iam_policy.billing_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/billing_account_iam_policy) | resource |
| [external_external.gcloud_billing_budgets_list](https://registry.terraform.io/providers/hashicorp/external/latest/docs/data-sources/external) | data source |
| [google_billing_account.account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/billing_account) | data source |
| [google_iam_policy.billing_account](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/iam_policy) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_billing_account_id"></a> [billing\_account\_id](#input\_billing\_account\_id) | Google Billing Account ID (one of billing\_account\_id or billing\_account\_name must be specified) | `string` | `null` | no |
| <a name="input_billing_account_name"></a> [billing\_account\_name](#input\_billing\_account\_name) | Google Billing Account Display Name (one of billing\_account\_id or billing\_account\_name must be specified) | `string` | `null` | no |
| <a name="input_billing_project_id"></a> [billing\_project\_id](#input\_billing\_project\_id) | Project used as the quota project for the gcloud budget list (gcloud\_command).<br/>Required only when gcloud\_command is set. The Terraform resources use the<br/>caller's google provider; see the README for the billing\_project and<br/>user\_project\_override settings it needs. | `string` | `null` | no |
| <a name="input_budgets"></a> [budgets](#input\_budgets) | Budgets to create, keyed by display name. amount is in the billing account's<br/>currency. projects takes project IDs (empty: the whole account), services takes<br/>service IDs without the services/ prefix (e.g. 6F81-5844-456A for Compute Engine;<br/>empty: all services). Alerts default to 50%, 70% and 100% of current spend,<br/>counting all credits. | <pre>map(object({<br/>    alert_pubsub_topic               = optional(string),<br/>    alert_spend_basis                = optional(string),<br/>    alert_spent_percents             = optional(list(number)),<br/>    amount                           = number<br/>    calendar_period                  = optional(string)<br/>    credit_types_treatment           = optional(string)<br/>    custom_period_end_date           = optional(string)<br/>    custom_period_start_date         = optional(string)<br/>    labels                           = optional(map(string))<br/>    monitoring_notification_channels = optional(list(string))<br/>    projects                         = optional(list(string))<br/>    services                         = optional(list(string))<br/>  }))</pre> | `{}` | no |
| <a name="input_gcloud_command"></a> [gcloud\_command](#input\_gcloud\_command) | Path to the gcloud cli. Set to the path to the gcloud cli (this will be "gcloud"<br/>for most users, or "/path/to/gcloud" if you have installed it in a non-standard<br/>location). Defaults to null, which disables the gcloud query as well as the<br/>ability to output a list of unmanaged budgets. | `string` | `null` | no |
| <a name="input_iam_policy"></a> [iam\_policy](#input\_iam\_policy) | Authoritative IAM policy for the billing account: a map of role to members.<br/>It replaces every role on the account, so list every admin and user to keep.<br/>null (the default) leaves the account's IAM policy unmanaged. | `map(list(string))` | `null` | no |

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
