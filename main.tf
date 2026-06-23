resource "libvirt_volume" "disk" {
  name = "${var.name}.qcow2"
  pool = var.pool

  backing_store = {
    path   = var.base_image_path
    format = { type = "qcow2" }
  }

  capacity = var.disk_size * 1024 * 1024 * 1024 # Convert GB to bytes

  target = {
    format = { type = "qcow2" }
  }
}

resource "libvirt_volume" "extra" {
  for_each = { for i, d in var.extra_disks : tostring(i) => d }

  name     = "${var.name}-data-${each.key}.qcow2"
  pool     = var.pool
  capacity = each.value.size * 1024 * 1024 * 1024

  target = {
    format = { type = "qcow2" }
  }
}

resource "libvirt_cloudinit_disk" "init" {
  name           = "${var.name}-cloudinit.iso"
  meta_data      = "instance-id: ${var.name}\nlocal-hostname: ${var.name}\n"
  user_data      = var.cloud_init_user_data
  network_config = var.cloud_init_network_config
}

# Copy the cloudinit ISO from /tmp into the persistent pool.
# ignore_changes = all: after a reboot /tmp is cleared and libvirt_cloudinit_disk
# regenerates a new path, but the volume in the pool is already correct — no update needed.
resource "libvirt_volume" "cloudinit" {
  name = "${var.name}-cloudinit.iso"
  pool = var.pool

  create = {
    content = {
      url = libvirt_cloudinit_disk.init.path
    }
  }

  lifecycle {
    ignore_changes = all
  }
}

resource "libvirt_domain" "this" {
  name        = var.name
  type        = "kvm"
  vcpu        = var.vcpu
  memory      = var.memory
  memory_unit = "MiB"
  running     = true
  autostart   = var.autostart

  os = {
    type      = "hvm"
    type_arch = "x86_64"
  }

  cpu = var.cpu_passthrough ? { mode = "host-passthrough" } : null

  features = {
    acpi = true
    apic = {}
  }

  devices = {
    disks = concat(
      [
        {
          device    = "cdrom"
          read_only = true
          source    = { volume = { pool = var.pool, volume = libvirt_volume.cloudinit.name } }
          target    = { dev = "hda", bus = "ide" }
        },
        {
          source = { volume = { pool = var.pool, volume = libvirt_volume.disk.name } }
          target = { dev = "vda", bus = "virtio" }
          driver = { name = "qemu", type = "qcow2" }
        }
      ],
      [for idx, vol in libvirt_volume.extra : {
        source = { volume = { pool = var.pool, volume = vol.name } }
        target = { dev = "vd${["b", "c", "d", "e", "f", "g", "h"][tonumber(idx)]}", bus = "virtio" }
        driver = { name = "qemu", type = "qcow2" }
      }]
    )

    interfaces = [for net in var.network_interfaces : {
      source         = { network = { network = net } }
      model          = { type = "virtio" }
      wait_for_lease = var.wait_for_lease
    }]

    consoles = [{
      type        = "pty"
      target_type = "serial"
      target_port = "0"
    }]
  }
}
