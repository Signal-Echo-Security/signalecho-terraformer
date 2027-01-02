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
  description = "Published Signal Echo Docker Hub index digest with a verified linux/arm64 manifest."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^docker\\.io/ferreiraad/signal-echo@sha256:[a-f0-9]{64}$", var.image))
    error_message = "Use docker.io/ferreiraad/signal-echo@sha256:<64 lowercase hexadecimal digits>."
  }
}

variable "enable_mongodb_projection" {
  description = "Give the intranet app access to the existing MongoDB alert projection after its private data path is approved."
  type        = bool
  default     = false
  nullable    = false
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
