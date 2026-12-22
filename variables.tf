variable "billing_account_id" {
  description = "Google Billing Account ID (one of billing_account_id or billing_account_name must be specified)"
  type        = string
  default     = null
}

variable "billing_account_name" {
  description = "Google Billing Account Display Name (one of billing_account_id or billing_account_name must be specified)"
  type        = string
  default     = null
}

variable "billing_project_id" {
  description = <<-EOT
    Project used as the quota project for the gcloud budget list (gcloud_command).
    Required only when gcloud_command is set. The Terraform resources use the
    caller's google provider; see the README for the billing_project and
    user_project_override settings it needs.
  EOT
  type        = string
  default     = null
}

variable "iam_policy" {
  description = <<-EOT
    Authoritative IAM policy for the billing account: a map of role to members.
    It replaces every role on the account, so list every admin and user to keep.
    null (the default) leaves the account's IAM policy unmanaged.
  EOT
  type        = map(list(string))
  default     = null
}
