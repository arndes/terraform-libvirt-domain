variable "name" {
  type        = string
  description = "Name of the libvirt domain."
}

variable "vcpu" {
  type        = number
  default     = 1
  description = "Number of virtual CPUs."
}

variable "memory" {
  type        = number
  default     = 512
  description = "RAM allocated to the domain, in MiB."
}

variable "base_image_path" {
  type        = string
  description = "Absolute path to the base qcow2 image on the hypervisor."
}

variable "disk_size" {
  type        = number
  default     = 10 # 10 GiB
  description = "Disk size in GB. Required by the libvirt provider even when using a backing store."
}

variable "network_interfaces" {
  type        = list(string)
  description = "Ordered list of libvirt network names to attach to the domain."
}

variable "cloud_init_user_data" {
  type        = string
  default     = "#cloud-config\n"
  description = "Cloud-init user-data content (YAML string)."
}

variable "cloud_init_network_config" {
  type        = string
  default     = null
  description = "Cloud-init network-config content (YAML string). null disables it."
}

variable "wait_for_lease" {
  type        = bool
  default     = false
  description = "Wait for DHCP lease before marking the domain as ready."
}

variable "pool" {
  type        = string
  default     = "default"
  description = "Libvirt storage pool name for the VM disk."
}

variable "autostart" {
  type        = bool
  default     = false
  description = "Auto-start the domain when the host boots."
}

variable "extra_disks" {
  type = list(object({
    size = number
  }))
  default     = []
  description = "Additional data disks to attach (virtio, qcow2). Each entry: { size = <GB> }."

  validation {
    condition     = length(var.extra_disks) <= 7
    error_message = "At most 7 extra disks are supported (vdb–vdh)."
  }
}

variable "cpu_passthrough" {
  type        = bool
  default     = true
  description = "Enable host-passthrough CPU mode to expose host CPU features to the guest."
}
