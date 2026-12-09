[![License](https://img.shields.io/:license-apache-blue.svg)](http://www.apache.org/licenses/LICENSE-2.0.html)
[![CII Best Practices](https://bestpractices.coreinfrastructure.org/projects/73/badge)](https://bestpractices.coreinfrastructure.org/projects/73)
[![Puppet Forge](https://img.shields.io/puppetforge/v/simp/selinux.svg)](https://forge.puppetlabs.com/simp/selinux)
[![Puppet Forge Downloads](https://img.shields.io/puppetforge/dt/simp/selinux.svg)](https://forge.puppetlabs.com/simp/selinux)
[![Build Status](https://travis-ci.org/simp/pupmod-simp-selinux.svg)](https://travis-ci.org/simp/pupmod-simp-selinux)

# pupmod-simp-selinux

#### Table of Contents

<!-- vim-markdown-toc GFM -->

* [Description](#description)
* [Setup](#setup)
  * [What selinux affects](#what-selinux-affects)
* [Usage](#usage)
  * [SELinux login mappings](#selinux-login-mappings)
* [Breaking changes in 5.0.0](#breaking-changes-in-500)
* [Reference](#reference)
* [Limitations](#limitations)
* [Development](#development)

<!-- vim-markdown-toc -->

## Description

Manage active SELinux state and state after a reboot.

## Setup

### What selinux affects

Manages the following:

* The running state of SELinux
* `/etc/selinux/config` file
* SELinux-related packages
    * `mcstrans`
    * `checkpolicy`
    * etc.
* SELinux-related services
    * `mcstrans`
    * `restorecond`
* SELinux login mappings listed in `selinux::login_resources`, through
  `vox_selinux::login`

## Usage

    include 'selinux'

### Enabling SELinux on a host where it is disabled

A host that boots with SELinux disabled (`selinux=0` on the kernel command
line, or `SELINUX=disabled` in `/etc/selinux/config`) has an unlabeled
filesystem, and booting it straight into enforcing mode stops systemd from
starting. When SELinux is disabled and `selinux::ensure` enables it, this
module:

1. sets the host to boot in permissive mode (`SELINUX=permissive`, and
   `enforcing=0` when `kernel_enforce` is set) and requests a relabel
   (`/.autorelabel`), whatever `autorelabel` is set to;
2. after the reboot (and the relabel's own reboot), switches the host to
   `enforcing` on the next Puppet run, if `selinux::ensure` asks for it.

Facter reports SELinux disabled in most image builds and containers, so images
built with this module also get `SELINUX=permissive` and `/.autorelabel`. If
your image tooling labels the filesystem itself, set
`selinux::permissive_first_boot: false` to write the target state directly.

### SELinux login mappings

`selinux::login_resources` declares a `vox_selinux::login` resource for each
entry:

```yaml
selinux::login_resources:
  "%admins":
    selinux_user: staff_u
    selinux_mlsrange: "s0-s0:c0.c1023"
```

New code can declare `vox_selinux::login` directly instead.

Manage each login in only one place. `selinux::login_resources` and
`vox_selinux::login` (declared directly, through the `vox_selinux::login`
Hash parameter, or by another module) each declare a `selinux_login`
resource named after the login, so listing the same login in two places
fails to compile with a duplicate declaration error.

## Breaking changes in 5.0.0

* The `selinux_login` type and provider are gone. `simp/vox_selinux` 6.x ships
  its own `selinux_login` type with different properties, and the two could
  not coexist. Replace `selinux_login` resources with `vox_selinux::login`:

  ```puppet
  vox_selinux::login { 'admins':
    selinux_login_name => '%admins',
    selinux_user       => 'staff_u',
    selinux_mlsrange   => 's0-s0:c0.c1023',
  }
  ```

* In `selinux::login_resources`, `seuser` and `mls_range` are deprecated in
  favor of `selinux_user` and `selinux_mlsrange`. They still work, with a
  warning. If an entry sets both spellings, the new key wins.
* Every present entry must set an SELinux user; an entry that only changed
  the MLS range of an existing mapping now fails to compile.
* An entry without `selinux_mlsrange` (or `mls_range`) sets the mapping to the
  SELinux user's default MLS range. The old type left an existing mapping's
  range alone.
* Entries accept only `ensure`, `selinux_user`, `selinux_mlsrange`, `seuser`,
  `mls_range` and `force`. Metaparameters such as `require` or `notify` now
  fail compilation.
* MLS ranges must be written untranslated (`s0-s0:c0.c1023`), not as
  `mcstrans` names (`SystemLow-SystemHigh`), or the mapping is changed on
  every run.
* Setting `vox_selinux::mode` or `vox_selinux::type` (or
  `vox_selinux::config::mode` or `vox_selinux::config::type` in Hiera) now
  fails compilation, even to a value that matches this module's. They make
  `vox_selinux` edit the `/etc/selinux/config` settings and running mode that
  this module manages, and the two can undo each other's changes. Remove them
  and use `selinux::ensure` (for `vox_selinux::mode`) and `selinux::mode` (for
  `vox_selinux::type`) instead. `selinux::mode` accepts `targeted` and `mls`;
  `vox_selinux`'s `minimum` has no equivalent.

## Reference

See the [REFERENCE.md][./REFERENCE.md] for a comprehensive overview of the
module components.

## Limitations

SIMP Puppet modules are generally intended for use on Red Hat Enterprise
Linux and compatible distributions, such as CentOS. Please see the
[`metadata.json` file](./metadata.json) for the most up-to-date list of
supported operating systems, Puppet versions, and module dependencies.

## Development

Please read our [Contribution Guide](https://simp.readthedocs.io/en/stable/contributors_guide/index.html).

If you find any issues, they can be submitted to our
[JIRA](https://simp-project.atlassian.net).
