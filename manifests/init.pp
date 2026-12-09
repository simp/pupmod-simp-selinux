# @summary Manage active SELinux state and state after a reboot
#
# This class manages `/etc/selinux/config` and the running SELinux mode, so
# `vox_selinux::mode` and `vox_selinux::type` (or `vox_selinux::config::mode`
# and `vox_selinux::config::type`) must not be set alongside it: `vox_selinux`
# would edit the same settings, and the two can undo each other's changes.
# Compilation fails if any of them is set, even to a matching value. Use
# `ensure` and `mode` instead.
#
# @param ensure
#   The state that SELinux should be in.
#   Since you are calling this class, we assume that you want to enforce.
#   Use this instead of `vox_selinux::mode`.
#
# @param mode
#   The SELinux type you want to enforce.
#   Note, it is quite possible that `mls` will render your system inoperable.
#   Use this instead of `vox_selinux::type`.
#
# @param autorelabel
#   Also request a relabel (`/.autorelabel`) when switching from permissive to
#   enforcing. Enabling SELinux from the disabled state always requests one
#   unless `permissive_first_boot` is `false`; see that parameter.
#
# @param permissive_first_boot
#   When SELinux is disabled on the running system and `ensure` enables it,
#   boot in permissive mode first (`SELINUX=permissive`, and `enforcing=0`
#   with `kernel_enforce`) and request a relabel, whatever `autorelabel` is set
#   to. Booting an unlabeled filesystem in enforcing mode leaves the host
#   unable to start. Once the host reports SELinux enabled, the next run
#   switches it to `enforcing`.
#
#   Set to `false` to write the target state directly with no forced relabel,
#   for example in an image build whose tooling labels the filesystem itself.
#   Facter reports SELinux disabled in most image builds and containers, so
#   with the default those images ship with `SELINUX=permissive` and
#   `/.autorelabel`.
#
# @param manage_utils_package
#   If true, ensure policycoreutils-python is installed. This is a supplemental
#   package that is required by semanage.
#
# @param manage_mcstrans_package
#   Manage the `mcstrans` package.
#
# @param manage_mcstrans_service
#   Manage the `mcstrans` service.
#
# @param mcstrans_service_name
#  The `mcstrans` service name.
#
# @param mcstrans_package_name
#  The `mcstrans` package name.
#
# @param manage_restorecond_package
#   Manage the `restorecond` package.
#
# @param manage_restorecond_service
#   Manage the `restorecond` service.
#
# @param restorecond_package_name
#   The `restorecond` package name.
#
# @param kernel_enforce
#   Add the SELinux settings to the default kernel settings.
#
# @param package_ensure The ensure status of packages to be installed
#
# @param login_resources
#   SELinux login mappings to manage, keyed by Linux user or `%`-prefixed
#   group. Each entry is declared as a `vox_selinux::login` resource; see
#   `Selinux::LoginResource` for its options:
#
#   * `ensure`: `present` (the default) or `absent`
#   * `selinux_user`: the SELinux user to map to; required unless `absent`
#   * `selinux_mlsrange`: the MLS range. If unset, the mapping gets the
#     SELinux user's default range, replacing any existing range. Use the
#     untranslated form (`s0-s0:c0.c1023`, not `SystemLow-SystemHigh`),
#     since `vox_selinux` compares the raw value.
#   * `force`: allow removing the `__default__` or `root` mapping
#
#   The `seuser` and `mls_range` keys of this module's former `selinux_login`
#   type are deprecated. They still work, with a warning, and are translated
#   to `selinux_user` and `selinux_mlsrange`. When an entry sets both
#   spellings, for example from different Hiera layers, the new key wins.
#   New code should declare `vox_selinux::login` directly.
#
#   Changing the `__default__` or `root` mapping requests a relabel at the
#   next boot (`/.autorelabel`).
#
#   Entries are only managed while SELinux is not disabled.
#
#   A deep merge strategy is used when performing APL lookups on this value by
#   default.
#
#   @example Change __default__ to user_u
#     ---
#     selinux::login_resources:
#       "__default__":
#         selinux_user: user_u
#         selinux_mlsrange: s0
#       "%admins":
#         selinux_user: staff_u
#         selinux_mlsrange: "s0-s0:c0.c1023"
#
class selinux (
  # defaults are in module data
  Boolean                $manage_mcstrans_package,
  Boolean                $manage_mcstrans_service,
  String                 $mcstrans_package_name,
  String                 $mcstrans_service_name,
  Boolean                $manage_restorecond_package,
  Boolean                $manage_restorecond_service,
  String                 $restorecond_package_name,
  Selinux::State         $ensure                      = 'enforcing',
  Boolean                $kernel_enforce              = false,
  Boolean                $autorelabel                 = false,
  Boolean                $permissive_first_boot       = true,
  Boolean                $manage_utils_package        = true,
  String                 $package_ensure              = simplib::lookup('simp_options::package_ensure', { 'default_value' => 'present' }),
  Enum['targeted','mls'] $mode                        = 'targeted',
  Optional[Hash[String[1], Selinux::LoginResource]] $login_resources = undef
) {
  $state = $ensure ? {
    true    => 'enforcing',
    false   => 'disabled',
    default => $ensure
  }

  contain 'selinux::install'
  contain 'selinux::config'
  contain 'selinux::service'
  contain 'vox_selinux'

  # vox_selinux::config edits SELINUX= and SELINUXTYPE= in /etc/selinux/config
  # with file_line, and runs setenforce, when its mode or type is set.
  # selinux::config manages the same file and state, so the two can undo each
  # other's changes. Check vox_selinux::config rather than vox_selinux:
  # vox_selinux passes undef through when its own parameter is unset, so
  # vox_selinux::config::mode and ::type can also be set in Hiera directly.
  if $vox_selinux::config::mode =~ NotUndef {
    fail("selinux: vox_selinux::mode or vox_selinux::config::mode is set ('${vox_selinux::config::mode}'). It conflicts with the selinux class, which manages /etc/selinux/config and the running SELinux mode. Unset it and use selinux::ensure instead.")
  }
  if $vox_selinux::config::type =~ NotUndef {
    fail("selinux: vox_selinux::type or vox_selinux::config::type is set ('${vox_selinux::config::type}'). It conflicts with the selinux class, which manages /etc/selinux/config. Unset it and use selinux::mode instead.")
  }

  Class['selinux::install']
  -> Class['selinux::config']
  ~> Class['selinux::service']

  if $login_resources {
    if $facts['os']['selinux']['current_mode'] and ($facts['os']['selinux']['current_mode'] != 'disabled') {
      $login_resources.each |$login, $options| {
        selinux::login { $login: options => $options }
      }
    }
  }
}
