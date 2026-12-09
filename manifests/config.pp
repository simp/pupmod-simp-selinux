# @summary Set global SELinux system parameters
#
class selinux::config {
  assert_private()

  reboot_notify { 'selinux': reason => 'A reboot is required to modify the selinux state' }

  # A host that boots with SELinux disabled has an unlabeled filesystem. Booting
  # it straight into enforcing mode stops systemd from starting, so enable
  # SELinux in permissive mode first, with a mandatory relabel. Once the host
  # reports SELinux enabled, the next run moves it to enforcing.
  $_enabling = !$facts['os']['selinux']['enabled'] and $selinux::state in ['enforcing', 'permissive']

  $_boot_state = $_enabling ? {
    true    => 'permissive',
    default => $selinux::state,
  }

  selinux_state { 'set_selinux_state':
    ensure      => $selinux::ensure,
    autorelabel => $selinux::autorelabel or $_enabling,
    notify      => Reboot_notify['selinux']
  }

  if $selinux::kernel_enforce {
    if $selinux::state == 'disabled' {
      kernel_parameter { 'selinux':
        value  => '0',
        notify => Reboot_notify['selinux']
      }
    }
    else {
      kernel_parameter { 'selinux':
        value  => '1',
        notify => Reboot_notify['selinux']
      }

      if $_boot_state == 'permissive' {
        kernel_parameter { 'enforcing':
          value  => '0',
          notify => Reboot_notify['selinux']
        }
      }
      else {
        kernel_parameter { 'enforcing':
          value  => '1',
          notify => Reboot_notify['selinux']
        }
      }
    }
  }

  file { '/etc/selinux/config':
    ensure  => 'file',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => epp("${module_name}/etc/selinux/config",
      {
        state => $_boot_state,
        mode  => $selinux::mode
      }
    )
  }
}
