# Options for one entry of `selinux::login_resources`
#
# `selinux_user` and `selinux_mlsrange` match the parameters of
# `vox_selinux::login`. `seuser` and `mls_range` are their deprecated
# spellings from the `selinux_login` type that this module used to ship.
# `force` allows removing the `__default__` and `root` mappings.
type Selinux::LoginResource = Struct[{
  Optional['ensure']           => Enum['present', 'absent'],
  Optional['selinux_user']     => String[1],
  Optional['selinux_mlsrange'] => String[1],
  Optional['seuser']           => String[1],
  Optional['mls_range']        => String[1],
  Optional['force']            => Boolean,
}]
