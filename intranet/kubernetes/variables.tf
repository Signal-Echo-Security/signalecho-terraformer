variable "kubeconfig_path" {
  description = "Path to the operator's approved kubeconfig for the intranet cluster."
  type        = string
  nullable    = false
}

variable "kubeconfig_context" {
  description = "Explicit intranet cluster context."
  type        = string
  nullable    = false

  validation {
    condition     = trimspace(var.kubeconfig_context) != ""
    error_message = "Select a named kubeconfig context."
  }
}

variable "image" {
  description = "Approved Signal Echo application image pinned to a digest that supports linux/arm64."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[^[:space:]@]+@sha256:[a-f0-9]{64}$", var.image))
    error_message = "Use an image reference pinned to a sha256 registry digest."
  }
}

variable "intranet_gateway" {
  description = "Namespace and pod labels of the approved private gateway. Null keeps the workload closed to inbound traffic."
  type = object({
    namespace  = string
    pod_labels = map(string)
  })
  default = null

  validation {
    condition = var.intranet_gateway == null ? true : (
      trimspace(var.intranet_gateway.namespace) != "" && length(var.intranet_gateway.pod_labels) > 0
    )
    error_message = "A gateway requires an explicit namespace and at least one pod label."
  }
}
