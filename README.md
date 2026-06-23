# module: domain

Creates a KVM domain backed by cloud-init on a libvirt hypervisor. The primary disk is a thin CoW clone of a base qcow2 image.

## Usage

### Single NIC, DHCP

```hcl
module "vm" {
  source = "github.com/arndes/terraform-libvirt-domain?ref=v0.1.0"

  name               = "myvm"
  base_image_path    = "/var/lib/libvirt/images/ubuntu-24.04-server-cloudimg-amd64.img"
  disk_size          = 20
  network_interfaces = ["default"]

  cloud_init_user_data      = file("${path.module}/user-data.yaml")
  cloud_init_network_config = file("${path.module}/network-config.yaml")
}
```

### Two NICs — first DHCP, second static with a route

```hcl
module "vm" {
  source = "github.com/arndes/terraform-libvirt-domain?ref=v0.1.0"

  name               = "myvm"
  base_image_path    = "/var/lib/libvirt/images/ubuntu-24.04-server-cloudimg-amd64.img"
  disk_size          = 20
  network_interfaces = [module.net1.network_name, module.net2.network_name]

  cloud_init_user_data = file("${path.module}/user-data.yaml")
  cloud_init_network_config = templatefile("${path.module}/network-config.yaml.tpl", {
    vm_address = "10.0.2.10/24"
    gateway    = module.net2.gateway
    route_dest = "1.2.3.4/32"
  })
}
```

### Extra data disks

```hcl
module "vm" {
  source = "github.com/arndes/terraform-libvirt-domain?ref=v0.1.0"

  name               = "myvm"
  base_image_path    = "/var/lib/libvirt/images/ubuntu-24.04-server-cloudimg-amd64.img"
  disk_size          = 20
  network_interfaces = ["default"]

  extra_disks = [
    { size = 50 },
    { size = 100 },
  ]
}
```

Extra disks are attached as virtio devices `vdb`–`vdh` (maximum 7).

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `name` | `string` | — | Name of the libvirt domain. |
| `base_image_path` | `string` | — | Absolute path to the base qcow2 image on the hypervisor. |
| `disk_size` | `number` | `10` | Primary disk size in GiB. Required even with a backing store. |
| `vcpu` | `number` | `1` | Number of virtual CPUs. |
| `memory` | `number` | `512` | RAM in MiB. |
| `pool` | `string` | `"default"` | Libvirt storage pool for VM disks. |
| `network_interfaces` | `list(string)` | — | Ordered list of libvirt network names. Each becomes a virtio NIC. |
| `cloud_init_user_data` | `string` | `"#cloud-config\n"` | Cloud-init user-data content (YAML string). |
| `cloud_init_network_config` | `string` | `null` | Cloud-init network-config content (YAML string). `null` disables it. |
| `extra_disks` | `list(object({ size = number }))` | `[]` | Additional data disks in GiB. Maximum 7. |
| `wait_for_lease` | `bool` | `false` | Wait for a DHCP lease before marking the domain ready. |
| `autostart` | `bool` | `false` | Auto-start the domain when the host boots. |
| `cpu_passthrough` | `bool` | `true` | Enable `host-passthrough` CPU mode. Set to `false` for nested virt or cross-arch scenarios. |

## Outputs

| Name | Description |
|------|-------------|
| `domain_name` | Name of the created libvirt domain. |

## Cloud-init

`cloud_init_network_config` defaults to `null`. Callers must supply the network config explicitly via `file()` or `templatefile()`. The module has no built-in fallback.

**Always match interfaces by name, not MAC address:**

```yaml
# network-config.yaml
version: 2
ethernets:
  ens2:
    match:
      name: enp0s2   # PCI-stable altname; survives VM recreation
    dhcp4: true
```

Matching by `macaddress:` will break after a `terraform destroy && terraform apply` because the `lifecycle { ignore_changes = all }` on the cloud-init volume prevents the ISO from being re-uploaded with the new MAC.

### KVM virtio NIC naming

NICs are named by attachment order (first entry in `network_interfaces` = first NIC):

| Order | Kernel name | Altname (use in `match: name:`) |
|-------|-------------|----------------------------------|
| 1st | `ens2` | `enp0s2` |
| 2nd | `ens3` | `enp0s3` |
| 3rd | `ens4` | `enp0s4` |

## Design notes

- **Backing store**: the primary disk is a thin CoW clone of `base_image_path`. Changes are written to the clone only.
- **Cloud-init two-step**: the ISO is written to `/tmp` by `libvirt_cloudinit_disk`, then copied into the pool by `libvirt_volume`. The pool copy has `lifecycle { ignore_changes = all }` — after a host reboot `/tmp` is cleared, but the pool copy remains authoritative.
- **Extra disk ordering**: removing a disk from the middle of `extra_disks` re-numbers the remaining keys and shifts device letters (`vdb`, `vdc`, …). Always append new disks at the end; never remove from the middle of a running VM.

## Requirements

| Provider | Version |
|----------|---------|
| `dmacvicar/libvirt` | no constraint (tested with `0.9.8`) |
