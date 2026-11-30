variable "app_name" {
  type        = string
  default     = "cicdlab"
  description = "Short name used in resource names. Must match APP_NAME in scripts/bootstrap-azure.sh."
}

variable "initial_image" {
  type        = string
  description = "Image the apps start with, for example ghcr.io/<owner>/azure-ci-cd-lab:latest (built by the first run of the pipeline). The pipeline replaces it on every deploy."
}

variable "log_daily_quota_gb" {
  type        = number
  default     = 0.1
  description = "Hard daily ingestion cap on Log Analytics: a cost guardrail for the lab."
}
