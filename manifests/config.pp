# @summary Set global SELinux system parameters
#
class selinux::config {
  assert_private()

  reboot_notify { 'selinux': reason => 'A reboot is required to modify the selinux state' }

  # A host that boots with SELinux disabled has an unlabeled filesystem. Booting
  # it straight into enforcing mode stops systemd from starting, so enable
  # SELinux in permissive mode first; selinux_state requests the relabel
  # (relabel_on_enable). Once the host reports SELinux enabled, the next run
  # moves it to enforcing.
  $_enabling = (
    $selinux::permissive_first_boot
    and !$facts['os']['selinux']['enabled']
    and $selinux::state in ['enforcing', 'permissive']
  )

  $_boot_state = $_enabling ? {
    true    => 'permissive',
    default => $selinux::state,
  }

  selinux_state { 'set_selinux_state':
    ensure            => $selinux::ensure,
    autorelabel       => $selinux::autorelabel,
    relabel_on_enable => $selinux::permissive_first_boot,
    notify            => Reboot_notify['selinux']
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

      kernel_parameter { 'enforcing':
        value  => bool2str($_boot_state == 'enforcing', '1', '0'),
        notify => Reboot_notify['selinux']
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
