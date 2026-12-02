variable "image" {
  description = "The published Deployment Tracker API image pinned to a Git commit."
  type        = string
  default     = "ghcr.io/werqnet/deployment-tracker-api:84aa22dd88ae1afc683112616d5ef9f290ae32ec"
}

variable "internal_port" {
  description = "The port the service listens on inside the container."
  type        = number
  default     = 8080
}

variable "host_port" {
  description = "The port published on the host."
  type        = number
  default     = 8080
}

variable "restart_policy" {
  description = "The Docker restart policy for the application container."
  type        = string
  default     = "no"
}
