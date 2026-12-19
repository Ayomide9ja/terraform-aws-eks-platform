variable "name" {
  description = "Name prefix for VPC resources."
  type        = string
}

variable "cidr_block" {
  description = "VPC CIDR block, e.g. 10.0.0.0/16."
  type        = string
}

variable "az_count" {
  description = "Number of availability zones to span."
  type        = number
  default     = 3
}

variable "single_nat_gateway" {
  description = "Share one NAT gateway across AZs (cheaper, less resilient)."
  type        = bool
  default     = false
}

variable "cluster_name" {
  description = "EKS cluster name, used for subnet discovery tags."
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
