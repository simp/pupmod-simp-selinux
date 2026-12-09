# @summary Translate one `selinux::login_resources` entry into `vox_selinux::login`
#
# @api private
#
# @param options
#   The entry's options. See `Selinux::LoginResource`.
#
# @param login
#   The Linux user, or `%`-prefixed group, to map.
#
define selinux::login (
  Selinux::LoginResource $options = {},
  String[1]              $login   = $title,
) {
  assert_private()

  if $options['seuser'] =~ NotUndef and $options['selinux_user'] =~ NotUndef {
    fail("selinux::login_resources['${login}']: set only one of 'seuser' (deprecated) and 'selinux_user'")
  }
  if $options['mls_range'] =~ NotUndef and $options['selinux_mlsrange'] =~ NotUndef {
    fail("selinux::login_resources['${login}']: set only one of 'mls_range' (deprecated) and 'selinux_mlsrange'")
  }

  if $options['seuser'] =~ NotUndef {
    deprecation('selinux::login_resources seuser', "selinux::login_resources['${login}']: 'seuser' is deprecated, use 'selinux_user', or declare vox_selinux::login directly", false)
  }
  if $options['mls_range'] =~ NotUndef {
    deprecation('selinux::login_resources mls_range', "selinux::login_resources['${login}']: 'mls_range' is deprecated, use 'selinux_mlsrange', or declare vox_selinux::login directly", false)
  }

  $_ensure = pick($options['ensure'], 'present')
  $_selinux_user = $options['selinux_user'].lest || { $options['seuser'] }
  $_selinux_mlsrange = $options['selinux_mlsrange'].lest || { $options['mls_range'] }

  # Preserve the refusal of the selinux_login type this module used to ship
  if $_ensure == 'absent' and $login in ['__default__', 'root'] and !$options['force'] {
    fail("selinux::login_resources['${login}']: refusing to remove potentially unsafe entry '${login}'. Set 'force' to true to override")
  }

  if $_ensure == 'present' and $_selinux_user =~ Undef {
    fail("selinux::login_resources['${login}']: 'selinux_user' is required")
  }

  if $_ensure == 'present' {
    vox_selinux::login { "selinux::login ${login}":
      ensure             => 'present',
      selinux_login_name => $login,
      selinux_user       => $_selinux_user,
      selinux_mlsrange   => $_selinux_mlsrange,
    }

    $_mapping = Vox_selinux::Login["selinux::login ${login}"]
  } elsif $facts['os']['selinux']['enabled'] {
    # vox_selinux's selinux_login type can't remove a mapping the policy also
    # defines (`__default__`, `root`): once the local entry is gone, its
    # prefetch resets the resource to `present` and applies `selinux_user`,
    # which vox_selinux::login requires. Remove only the local entry here.
    $_login = stdlib::shell_escape($login)

    exec { "selinux::login ${login} remove":
      command => "semanage login -d ${_login}",
      onlyif  => "semanage login -l -C -n | awk '{ print \$1 }' | grep -qxF -- ${_login}",
      path    => ['/usr/sbin', '/sbin', '/usr/bin', '/bin'],
      require => Class['vox_selinux::config'],
      before  => Anchor['vox_selinux::module pre'],
    }

    $_mapping = Exec["selinux::login ${login} remove"]
  } else {
    $_mapping = undef
  }

  # Changing these mappings is cause to relabel everything at the next boot
  if $_mapping and $login in ['__default__', 'root'] {
    exec { "selinux::login ${login} autorelabel":
      command     => 'touch /.autorelabel',
      path        => ['/usr/bin', '/bin'],
      refreshonly => true,
      subscribe   => $_mapping,
    }
  }
}
